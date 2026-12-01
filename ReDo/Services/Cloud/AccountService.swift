import Foundation
import Observation
import Supabase
import SwiftData

struct Profile: Codable, Equatable, Sendable {
    let id: UUID
    let username: String
}

enum AccountError: LocalizedError {
    case notConfigured, usernameTaken, invalidUsername, invalidEmail, weakPassword, quotaExceeded

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "The app isn't connected to its server yet."
        case .usernameTaken: return "That username is taken."
        case .invalidUsername: return "Usernames are 3–20 letters, numbers, dots or underscores."
        case .invalidEmail: return "Enter a valid email address."
        case .weakPassword: return "Passwords need at least 8 characters."
        case .quotaExceeded:
            return "You've used your \(AccountService.quotaLabel) of photo storage. Delete problems in Browse to make room."
        }
    }
}

/// Sign-up / sign-in (username, email, password) via Supabase Auth.
/// Passwords go straight to Supabase (hashed server-side) and are never stored by the app.
@MainActor
@Observable
final class AccountService {
    enum State: Equatable {
        case loading
        case notConfigured
        case signedOut
        case awaitingConfirmation(email: String)
        case signedIn(Profile)
    }

    /// Per-user photo allotment. Must match `quota_bytes()` in supabase/schema.sql.
    /// Free tier = 1 GB storage total → 40 MB × ~25 users.
    nonisolated static let quotaBytes: Int64 = 40 * 1024 * 1024
    nonisolated static var quotaLabel: String {
        ByteCountFormatter.string(fromByteCount: quotaBytes, countStyle: .file)
    }
    static let bucket = "problem-images"

    private(set) var state: State = .loading
    private(set) var email: String?
    let client: SupabaseClient?

    init() {
        client = Self.makeClient()
        if client == nil { state = .notConfigured }
        #if DEBUG
        if LaunchOptions.skipAuth { useTestProfile() }
        #endif
    }

    // MARK: Test profile (debug builds)

    /// A local-only profile holding the example problems. Its data lives in its
    /// own on-device store (TestProfile.container), never syncs, and never
    /// mixes with a real account.
    private(set) var isTestProfile = false

    static let testProfile = Profile(id: UUID(uuidString: "00000000-0000-0000-0000-000000007E57")!,
                                     username: "test profile")

    func useTestProfile() {
        isTestProfile = true
        email = nil
        state = .signedIn(Self.testProfile)
    }

    func exitTestProfile() {
        isTestProfile = false
        state = client == nil ? .notConfigured : .signedOut
    }

    var profile: Profile? {
        if case .signedIn(let profile) = state { return profile }
        return nil
    }

    /// Storage folder name; must equal Postgres `auth.uid()::text` (lowercase).
    var folder: String? { isOffline ? nil : profile?.id.uuidString.lowercased() }

    /// True while on the test profile, where nothing talks to the server.
    var isOffline: Bool { isTestProfile }

    private static func makeClient() -> SupabaseClient? {
        guard let url = Bundle.main.url(forResource: "Secrets", withExtension: "plist"),
              let dict = NSDictionary(contentsOf: url),
              let urlString = dict["SUPABASE_URL"] as? String,
              let projectURL = URL(string: urlString), projectURL.scheme == "https",
              let key = dict["SUPABASE_ANON_KEY"] as? String, !key.isEmpty
        else { return nil }
        return SupabaseClient(supabaseURL: projectURL, supabaseKey: key,
                              options: SupabaseClientOptions(auth: .init(emitLocalSessionAsInitialSession: true)))
    }

    // MARK: Session

    /// Follows auth changes for the life of the app. A stored session counts as
    /// signed in even when offline/expired, so the app works without a network.
    func observeAuth(onUserChange: @escaping (UUID?) -> Void) async {
        guard let client else { return }
        for await (event, session) in client.auth.authStateChanges {
            // A real session never overrides the test profile while it's open.
            if isTestProfile { continue }
            switch event {
            case .initialSession, .signedIn, .tokenRefreshed, .userUpdated:
                if let session {
                    email = session.user.email
                    let fallback = session.user.userMetadata["username"]?.stringValue ?? "me"
                    state = .signedIn(Profile(id: session.user.id, username: fallback))
                    onUserChange(session.user.id)
                    await refreshProfile(id: session.user.id)
                } else if event == .initialSession {
                    state = .signedOut
                }
            case .signedOut, .userDeleted:
                email = nil
                state = .signedOut
                onUserChange(nil)
            default:
                break
            }
        }
    }

    private func refreshProfile(id: UUID) async {
        guard let client,
              let fetched: Profile = try? await client.from("profiles")
                .select("id, username").eq("id", value: id).single().execute().value
        else { return }
        if profile?.id == fetched.id { state = .signedIn(fetched) }
    }

    // MARK: Sign up / in / out

    static func validate(username: String) throws {
        guard username.range(of: #"^[A-Za-z0-9_.]{3,20}$"#, options: .regularExpression) != nil
        else { throw AccountError.invalidUsername }
    }

    static func validate(email: String) throws {
        guard email.range(of: #"^[^@\s]+@[^@\s]+\.[^@\s]+$"#, options: .regularExpression) != nil
        else { throw AccountError.invalidEmail }
    }

    static func validate(password: String) throws {
        guard password.count >= 8 else { throw AccountError.weakPassword }
    }

    func signUp(username: String, email: String, password: String) async throws {
        guard let client else { throw AccountError.notConfigured }
        let username = username.trimmingCharacters(in: .whitespaces)
        let email = email.trimmingCharacters(in: .whitespaces).lowercased()
        try Self.validate(username: username)
        try Self.validate(email: email)
        try Self.validate(password: password)

        let available: Bool = try await client.rpc("username_available", params: ["name": username])
            .execute().value
        guard available else { throw AccountError.usernameTaken }

        let response = try await client.auth.signUp(email: email, password: password,
                                                    data: ["username": .string(username)])
        if case .user = response {
            // Email confirmation is on: the session arrives after the link is tapped.
            state = .awaitingConfirmation(email: email)
        }
    }

    func signIn(email: String, password: String) async throws {
        guard let client else { throw AccountError.notConfigured }
        _ = try await client.auth.signIn(email: email.trimmingCharacters(in: .whitespaces).lowercased(),
                                         password: password)
    }

    func resendConfirmation(email: String) async throws {
        guard let client else { throw AccountError.notConfigured }
        try await client.auth.resend(email: email, type: .signup)
    }

    func backToSignIn() { state = .signedOut }

    /// Uploads anything pending, signs out, and clears this device's copy.
    func signOut(context: ModelContext) async {
        try? await SyncService.shared.sync(context: context, account: self)
        try? await client?.auth.signOut(scope: .local)
        LocalStore.wipe(context)
    }

    /// Deletes photos, rows and the auth user, then clears this device.
    func deleteAccount(context: ModelContext) async throws {
        guard let client, let folder else { throw AccountError.notConfigured }
        let bucket = client.storage.from(Self.bucket)
        while true {
            let files = try await bucket.list(path: folder)
            guard !files.isEmpty else { break }
            _ = try await bucket.remove(paths: files.map { "\(folder)/\($0.name)" })
        }
        try await client.rpc("delete_account").execute()
        try? await client.auth.signOut(scope: .local)
        LocalStore.wipe(context)
        state = .signedOut
    }

    /// Bytes this user has in cloud storage (server's count).
    func storageUsed() async -> Int64? {
        guard let client, !isOffline else { return nil }
        return try? await client.rpc("storage_used_bytes").execute().value
    }
}

/// Local SwiftData store helpers tied to the signed-in user.
enum LocalStore {
    private static let ownerKey = "localStoreOwner"

    /// Photo bytes this device would upload; matches cloud usage once synced.
    static func photoBytes(_ problems: [Problem]) -> Int64 {
        problems.reduce(0) { $0 + Int64($1.problemImage.count + $1.solutionImage.count) }
    }

    /// Feedback text used only by debug sample data; real grades never use it.
    static let sampleFeedbackMarker = "Sample"

    /// Ties the device's store to the signed-in account. Anything on the device
    /// that isn't already this account's (another account's data, or data from
    /// before sign-in) is cleared, so a new account always starts blank. The
    /// account's own problems come back down from the server on sync.
    static func claim(for userID: UUID, context: ModelContext) {
        let owner = UserDefaults.standard.string(forKey: ownerKey)
        if owner != userID.uuidString { wipe(context) }
        UserDefaults.standard.set(userID.uuidString, forKey: ownerKey)
    }

    /// Removes debug sample problems that leaked into a real account before
    /// `claim` stopped adopting device data (2026-11-30). Also queues their
    /// server copies for deletion. Returns how many were removed.
    @discardableResult
    static func removeSampleData(_ context: ModelContext, folder: String?) -> Int {
        guard let problems = try? context.fetch(FetchDescriptor<Problem>()) else { return 0 }
        let samples = problems.filter { problem in
            problem.attempts.contains { $0.feedback == sampleFeedbackMarker }
        }
        for problem in samples {
            SyncService.shared.noteDeleted(problem, folder: folder)
            context.delete(problem)
        }
        if !samples.isEmpty { try? context.save() }
        return samples.count
    }

    /// One-time cleanup for attempts saved before redo photos were deleted
    /// after grading. Never touches problem or solution photos.
    static func purgeAttemptPhotos(_ context: ModelContext) {
        let descriptor = FetchDescriptor<Attempt>()
        guard let attempts = try? context.fetch(descriptor) else { return }
        var changed = false
        for attempt in attempts where !attempt.image.isEmpty {
            attempt.image = Data()
            changed = true
        }
        if changed { try? context.save() }
    }

    static func wipe(_ context: ModelContext) {
        // Delete object-by-object so unsaved inserts go too; attempts cascade.
        for problem in (try? context.fetch(FetchDescriptor<Problem>())) ?? [] { context.delete(problem) }
        for attempt in (try? context.fetch(FetchDescriptor<Attempt>())) ?? [] { context.delete(attempt) }
        try? context.save()
        UserDefaults.standard.removeObject(forKey: ownerKey)
        SyncService.shared.clearPendingDeletes()
    }
}

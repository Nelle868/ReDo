import Foundation
import Observation
import Supabase
import SwiftData

/// Local-first sync. SwiftData is what the UI reads; Supabase holds the
/// account's copy. Problem/solution photos upload once and are kept forever;
/// redo photos are deleted after grading, so only verdicts sync. Last write wins on `updated_at`.
@MainActor
@Observable
final class SyncService {
    static let shared = SyncService()

    private(set) var isSyncing = false
    private(set) var lastError: String?
    private(set) var lastSynced: Date?
    private var again = false

    private let pendingDeletesKey = "pendingRemoteDeletes"

    /// Fire-and-forget sync, coalescing overlapping requests.
    func request(context: ModelContext, account: AccountService) {
        guard account.folder != nil else { return }
        if isSyncing { again = true; return }
        Task {
            repeat {
                again = false
                do {
                    try await sync(context: context, account: account)
                    lastError = nil
                } catch {
                    lastError = error.localizedDescription
                }
            } while again
        }
    }

    func sync(context: ModelContext, account: AccountService) async throws {
        guard let client = account.client, let folder = account.folder else { return }
        isSyncing = true
        defer { isSyncing = false }
        try await pushDeletes(client)
        try await push(context: context, client: client, folder: folder)
        try await pull(context: context, client: client, folder: folder)
        try? context.save()
        lastSynced = .now
        NotificationScheduler.reschedule(context: context)
    }

    // MARK: Deletes

    /// Records a deleted problem so the server copy goes too (even if offline now).
    func noteDeleted(_ problem: Problem, folder: String?) {
        guard let folder, problem.imagesUploaded || !problem.needsUpload else { return }
        var pending = UserDefaults.standard.stringArray(forKey: pendingDeletesKey) ?? []
        pending.append("\(folder)|\(problem.remoteID.uuidString.lowercased())")
        UserDefaults.standard.set(pending, forKey: pendingDeletesKey)
    }

    func clearPendingDeletes() {
        UserDefaults.standard.removeObject(forKey: pendingDeletesKey)
    }

    private func pushDeletes(_ client: SupabaseClient) async throws {
        let pending = UserDefaults.standard.stringArray(forKey: pendingDeletesKey) ?? []
        for entry in pending {
            let parts = entry.split(separator: "|").map(String.init)
            guard parts.count == 2 else { continue }
            let (folder, id) = (parts[0], parts[1])
            _ = try await client.storage.from(AccountService.bucket)
                .remove(paths: [Self.path(folder, id, "problem"), Self.path(folder, id, "solution")])
            try await client.from("problems").delete().eq("id", value: id).execute()
            var remaining = UserDefaults.standard.stringArray(forKey: pendingDeletesKey) ?? []
            remaining.removeAll { $0 == entry }
            UserDefaults.standard.set(remaining, forKey: pendingDeletesKey)
        }
    }

    // MARK: Push

    private func push(context: ModelContext, client: SupabaseClient, folder: String) async throws {
        let problems = try context.fetch(FetchDescriptor<Problem>())
        let bucket = client.storage.from(AccountService.bucket)

        for problem in problems where problem.needsUpload {
            let id = problem.remoteID.uuidString.lowercased()
            if !problem.imagesUploaded {
                let used = (try? await client.rpc("storage_used_bytes").execute().value as Int64) ?? 0
                let size = Int64(problem.problemImage.count + problem.solutionImage.count)
                guard used + size <= AccountService.quotaBytes else { throw AccountError.quotaExceeded }
                for (kind, data) in [("problem", problem.problemImage), ("solution", problem.solutionImage)]
                where !data.isEmpty {   // text-only sides have no photo to upload
                    do {
                        try await bucket.upload(Self.path(folder, id, kind), data: data,
                                                options: FileOptions(contentType: "image/jpeg", upsert: false))
                    } catch let error as StorageError where error.statusCode == "409" {
                        // Already uploaded by an earlier, interrupted sync.
                    } catch let error as StorageError where error.statusCode == "403" {
                        throw AccountError.quotaExceeded   // server-side quota policy refused it
                    }
                }
                problem.imagesUploaded = true
            }
            try await client.from("problems").upsert(ProblemRow(problem, folder: folder)).execute()
            problem.needsUpload = false
        }

        let attempts = try context.fetch(FetchDescriptor<Attempt>())
        let rows = attempts.compactMap { attempt -> AttemptRow? in
            guard attempt.needsUpload, let problem = attempt.problem, !problem.needsUpload else { return nil }
            return AttemptRow(attempt, problemID: problem.remoteID)
        }
        if !rows.isEmpty {
            try await client.from("attempts").upsert(rows).execute()
            for attempt in attempts where attempt.needsUpload && attempt.problem?.needsUpload == false {
                attempt.needsUpload = false
            }
        }
        try? context.save()
    }

    // MARK: Pull

    private func pull(context: ModelContext, client: SupabaseClient, folder: String) async throws {
        let remote: [ProblemRow] = try await client.from("problems").select().execute().value
        let local = try context.fetch(FetchDescriptor<Problem>())
        var byID = Dictionary(local.map { ($0.remoteID, $0) }, uniquingKeysWith: { first, _ in first })
        let bucket = client.storage.from(AccountService.bucket)

        // Never pull leftover debug sample problems back down (see removeSampleData).
        let pendingDeletes = Set((UserDefaults.standard.stringArray(forKey: pendingDeletesKey) ?? [])
            .compactMap { $0.split(separator: "|").last.map(String.init) })
        for row in remote where !pendingDeletes.contains(row.id.uuidString.lowercased()) {
            if let problem = byID[row.id] {
                if !problem.needsUpload && row.updatedAt > problem.updatedAt { row.apply(to: problem) }
            } else {
                var problemImage = Data(), solutionImage = Data()
                if let path = row.problemPath { problemImage = try await bucket.download(path: path) }
                if let path = row.solutionPath { solutionImage = try await bucket.download(path: path) }
                let problem = Problem(problemImage: problemImage, solutionImage: solutionImage,
                                      course: row.course, topic: row.topic, missReason: row.missReason,
                                      problemText: row.problemText, solutionText: row.solutionText,
                                      link: row.link)
                problem.remoteID = row.id
                problem.dateAdded = row.dateAdded
                row.apply(to: problem)
                problem.imagesUploaded = true
                context.insert(problem)
                byID[row.id] = problem
            }
        }

        // Synced before but gone from the server → deleted on another device.
        let remoteIDs = Set(remote.map(\.id))
        for problem in local where !remoteIDs.contains(problem.remoteID)
            && !problem.needsUpload && problem.imagesUploaded {
            context.delete(problem)
        }

        let remoteAttempts: [AttemptRow] = try await client.from("attempts").select().execute().value
        let knownAttempts = Set(try context.fetch(FetchDescriptor<Attempt>()).map(\.remoteID))
        for row in remoteAttempts where !knownAttempts.contains(row.id) {
            guard let problem = byID[row.problemID], !problem.isDeleted else { continue }
            let attempt = Attempt(image: Data(), verdict: Verdict(rawValue: row.verdict) ?? .invalid,
                                  feedback: row.feedback, date: row.date)
            attempt.remoteID = row.id
            attempt.needsUpload = false
            attempt.problem = problem
            context.insert(attempt)
        }
    }

    nonisolated static func path(_ folder: String, _ id: String, _ kind: String) -> String {
        "\(folder)/\(id)-\(kind).jpg"
    }
}

// MARK: - Rows

struct ProblemRow: Codable, Sendable {
    let id: UUID
    let course: String
    let topic: String
    let missReason: String
    let dateAdded: Date
    let nextDue: Date
    let intervalDays: Int
    let redoCount: Int
    let mastery: String
    let hasRedFlag: Bool
    let correctsTowardNext: Int
    let problemPath: String?        // nil when that side is text-only
    let solutionPath: String?
    let problemText: String
    let solutionText: String
    let link: String
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id, course, topic, mastery, link
        case problemText = "problem_text", solutionText = "solution_text"
        case missReason = "miss_reason", dateAdded = "date_added", nextDue = "next_due"
        case intervalDays = "interval_days", redoCount = "redo_count", hasRedFlag = "has_red_flag"
        case correctsTowardNext = "corrects_toward_next", problemPath = "problem_path"
        case solutionPath = "solution_path", updatedAt = "updated_at"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        course = try c.decode(String.self, forKey: .course)
        topic = try c.decode(String.self, forKey: .topic)
        missReason = try c.decode(String.self, forKey: .missReason)
        dateAdded = try c.decode(Date.self, forKey: .dateAdded)
        nextDue = try c.decode(Date.self, forKey: .nextDue)
        intervalDays = try c.decode(Int.self, forKey: .intervalDays)
        redoCount = try c.decode(Int.self, forKey: .redoCount)
        mastery = try c.decode(String.self, forKey: .mastery)
        hasRedFlag = try c.decode(Bool.self, forKey: .hasRedFlag)
        correctsTowardNext = try c.decode(Int.self, forKey: .correctsTowardNext)
        problemPath = try c.decodeIfPresent(String.self, forKey: .problemPath)
        solutionPath = try c.decodeIfPresent(String.self, forKey: .solutionPath)
        problemText = try c.decodeIfPresent(String.self, forKey: .problemText) ?? ""
        solutionText = try c.decodeIfPresent(String.self, forKey: .solutionText) ?? ""
        link = try c.decodeIfPresent(String.self, forKey: .link) ?? ""
        updatedAt = try c.decode(Date.self, forKey: .updatedAt)
    }

    init(_ problem: Problem, folder: String) {
        let id = problem.remoteID.uuidString.lowercased()
        self.id = problem.remoteID
        course = problem.course
        topic = problem.topic
        missReason = problem.missReason
        dateAdded = problem.dateAdded
        nextDue = problem.nextDue
        intervalDays = problem.intervalDays
        redoCount = problem.redoCount
        mastery = problem.masteryRaw
        hasRedFlag = problem.hasRedFlag
        correctsTowardNext = problem.correctsTowardNext
        problemPath = problem.hasProblemImage ? SyncService.path(folder, id, "problem") : nil
        solutionPath = problem.hasSolutionImage ? SyncService.path(folder, id, "solution") : nil
        problemText = problem.problemText
        solutionText = problem.solutionText
        link = problem.link
        updatedAt = problem.updatedAt
    }

    func apply(to problem: Problem) {
        problem.course = course
        problem.problemText = problemText
        problem.solutionText = solutionText
        problem.link = link
        problem.topic = topic
        problem.missReason = missReason
        problem.nextDue = nextDue
        problem.intervalDays = intervalDays
        problem.redoCount = redoCount
        problem.masteryRaw = mastery
        problem.hasRedFlag = hasRedFlag
        problem.correctsTowardNext = correctsTowardNext
        problem.updatedAt = updatedAt
        problem.needsUpload = false
    }
}

struct AttemptRow: Codable, Sendable {
    let id: UUID
    let problemID: UUID
    let date: Date
    let verdict: String
    let feedback: String

    enum CodingKeys: String, CodingKey {
        case id, date, verdict, feedback
        case problemID = "problem_id"
    }

    init(_ attempt: Attempt, problemID: UUID) {
        id = attempt.remoteID
        self.problemID = problemID
        date = attempt.date
        verdict = attempt.verdictRaw
        feedback = attempt.feedback
    }
}

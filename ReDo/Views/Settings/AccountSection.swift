import SwiftUI
import SwiftData

/// Settings → Account: who's signed in, photo storage used vs. allotment,
/// sync status, sign out, delete account.
struct AccountSection: View {
    @Environment(AccountService.self) private var account
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var problems: [Problem]

    @State private var serverBytes: Int64?
    @State private var confirmingDelete = false
    @State private var working = false
    @State private var error: String?

    private var sync: SyncService { .shared }

    var body: some View {
        if account.isTestProfile {
            testProfileSection
        } else {
            accountSections
        }
    }

    private var testProfileSection: some View {
        Section {
            LabeledContent("Profile", value: "Test profile")
            #if DEBUG
            Button("Reset Example Problems") { TestProfile.reset() }
            #endif
            Button("Exit Test Profile") { account.exitTestProfile() }
        } header: {
            Text("Account")
        } footer: {
            Text("Example problems only. Stored on this device, never synced, separate from real accounts.")
        }
        .listRowBackground(Palette.surface)
    }

    @ViewBuilder
    private var accountSections: some View {
        Section {
            if let profile = account.profile {
                LabeledContent("Username", value: profile.username)
            }
            if let email = account.email {
                LabeledContent("Email", value: email)
            }
            storageRow
            syncRow
        } header: {
            Text("Account")
        }
        .listRowBackground(Palette.surface)
        .task { serverBytes = await account.storageUsed() }

        Section {
            Button("Sign Out") {
                working = true
                Task {
                    await account.signOut(context: context)
                    working = false
                }
            }
            .disabled(working)
            Button("Delete Account", role: .destructive) { confirmingDelete = true }
                .disabled(working)
            if let error {
                Text(error).textStyle(.small).foregroundStyle(Palette.danger)
            }
        } footer: {
            Text("Signing out removes your problems from this device. They come back when you sign in again.")
        }
        .listRowBackground(Palette.surface)
        .confirmationDialog("Delete your account?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete Account and All Problems", role: .destructive) {
                working = true
                Task {
                    do {
                        try await account.deleteAccount(context: context)
                    } catch {
                        self.error = error.localizedDescription
                    }
                    working = false
                }
            }
        } message: {
            Text("This permanently deletes your account, every problem and photo, and your redo history.")
        }
    }

    private var storageRow: some View {
        let used = serverBytes ?? LocalStore.photoBytes(problems)
        let fraction = min(1, Double(used) / Double(AccountService.quotaBytes))
        return VStack(alignment: .leading, spacing: Spacing.s) {
            HStack {
                Text("Photo storage").foregroundStyle(Palette.text)
                Spacer()
                Text("\(ByteCountFormatter.string(fromByteCount: used, countStyle: .file)) of \(AccountService.quotaLabel)")
                    .foregroundStyle(Palette.secondary)
                    .monospacedDigit()
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.surface2)
                    Capsule().fill(fraction > 0.9 ? Palette.danger : Palette.accent)
                        .frame(width: proxy.size.width * fraction)
                }
            }
            .frame(height: Metrics.barTrack)
        }
        .padding(.vertical, Spacing.xs)
        .accessibilityElement(children: .combine)
    }

    private var syncRow: some View {
        HStack {
            Text("Sync").foregroundStyle(Palette.text)
            Spacer()
            if sync.isSyncing {
                ProgressView()
            } else if let lastError = sync.lastError {
                Text(lastError)
                    .textStyle(.small)
                    .foregroundStyle(Palette.danger)
                    .multilineTextAlignment(.trailing)
            } else if let last = sync.lastSynced {
                Text("Up to date · \(last.formatted(.relative(presentation: .named)))")
                    .foregroundStyle(Palette.secondary)
            } else {
                Button("Sync Now") { sync.request(context: context, account: account) }
            }
        }
    }
}

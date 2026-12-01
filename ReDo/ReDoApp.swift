import SwiftUI
import SwiftData

@main
struct ReDoApp: App {
    @State private var account = AccountService()

    /// Real accounts' store. The test profile uses TestProfile.container instead.
    private static let container: ModelContainer = {
        do {
            return try ModelContainer(for: Problem.self, Attempt.self)
        } catch {
            fatalError("Couldn't open the ReDo database: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            AccountGate()
                .environment(account)
        }
        .modelContainer(Self.container)
    }
}

/// Shows sign-in until there's an account, then the app. Keeps the local
/// store tied to the signed-in user and kicks off sync.
struct AccountGate: View {
    @Environment(AccountService.self) private var account
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppearanceMode.storageKey) private var appearance: AppearanceMode = .system

    var body: some View {
        Group {
            switch account.state {
            case .loading:
                Palette.background.ignoresSafeArea()
            case .signedIn:
                #if DEBUG
                if account.isTestProfile {
                    RootView().modelContainer(TestProfile.container)
                } else {
                    RootView()
                }
                #else
                RootView()
                #endif
            default:
                AuthView()
            }
        }
        .animation(.easeInOut(duration: 0.25), value: account.state)
        .preferredColorScheme(appearance.colorScheme)
        .task {
            LocalStore.purgeAttemptPhotos(context)
            await account.observeAuth { userID in
                guard let userID else { return }
                LocalStore.claim(for: userID, context: context)
                LocalStore.removeSampleData(context, folder: account.folder)
                SyncService.shared.request(context: context, account: account)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { SyncService.shared.request(context: context, account: account) }
        }
    }
}

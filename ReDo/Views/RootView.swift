import SwiftUI
import SwiftData

/// Identifies one run through the Redo screen.
struct RedoRequest: Identifiable {
    let id = UUID()
    let queue: [Problem]
    let sourceID: String
}

struct RootView: View {
    @SceneStorage("selectedTab") private var selectedTab: AppTab = .today
    @AppStorage(AppearanceMode.storageKey) private var appearance: AppearanceMode = .system
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme

    @State private var showingAdd = false
    @State private var showingSettings = false
    @State private var redo: RedoRequest?
    @Namespace private var zoom

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()
            tab(.today) {
                TodayView(namespace: zoom,
                          onOpen: open,
                          onAdd: { showingAdd = true },
                          onSettings: { showingSettings = true },
                          onStreak: { selectedTab = .stats },
                          onToggleTheme: toggleTheme)
            }
            tab(.browse) { BrowseView(namespace: zoom, onOpen: open) }
            tab(.stats) { StatsView() }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { AppTabBar(selection: $selectedTab) }
        .tint(Palette.accent)
        .sheet(isPresented: $showingAdd) {
            AddProblemView { selectedTab = .today }
                .presentationSizing(.form)
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView().presentationSizing(.form)
        }
        .fullScreenCover(item: $redo) { request in
            RedoFlowView(request: request)
                .navigationTransition(.zoom(sourceID: request.sourceID, in: zoom))
        }
        .preferredColorScheme(appearance.colorScheme)
        .task {
            NotificationScheduler.reschedule(context: context)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { NotificationScheduler.reschedule(context: context) }
        }
    }

    /// Keeps every tab alive (scroll position, search text) while only one is visible.
    @ViewBuilder
    private func tab<Content: View>(_ tab: AppTab, @ViewBuilder content: () -> Content) -> some View {
        let isActive = selectedTab == tab
        content()
            .opacity(isActive ? 1 : 0)
            .allowsHitTesting(isActive)
            .accessibilityHidden(!isActive)
            .animation(.easeOut(duration: 0.2), value: isActive)
    }

    private func open(_ request: RedoRequest) { redo = request }

    private func toggleTheme() {
        appearance = colorScheme == .dark ? .light : .dark
    }
}

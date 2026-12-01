import SwiftUI
import SwiftData

/// Figma `Browse` screen: search, class filter chips, problems grouped by class.
/// Tapping a card starts an early "Practice" redo (section 4.3).
struct BrowseView: View {
    let namespace: Namespace.ID
    let onOpen: (RedoRequest) -> Void

    @Query(sort: \Problem.dateAdded, order: .reverse) private var problems: [Problem]
    @Environment(\.modelContext) private var context
    @Environment(AccountService.self) private var account
    @SceneStorage("browseFilter") private var filter = "All"
    @State private var query = ""
    @State private var pendingDelete: Problem?

    private var courses: [String] {
        var seen = Set<String>()
        return problems.map(\.displayCourse).filter { !$0.isEmpty && seen.insert($0).inserted }.sorted()
    }

    private var groups: [(course: String, items: [Problem])] {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        let visible = problems.filter { problem in
            (filter == "All" || problem.displayCourse == filter) &&
            (needle.isEmpty || "\(problem.course) \(problem.topic) \(problem.missReason)".lowercased().contains(needle))
        }
        let grouped = Dictionary(grouping: visible) { $0.displayCourse.isEmpty ? "Other" : $0.displayCourse }
        return grouped.keys.sorted().map { ($0, grouped[$0]!) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Browse")
                    .textStyle(.largeTitle)
                    .tracking(-0.9)
                    .foregroundStyle(Palette.text)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, Spacing.s)
                    .padding(.bottom, 10)
                    .frame(minHeight: 76, alignment: .bottom)

                searchField

                ScrollView(.horizontal) {
                    HStack(spacing: Spacing.s) {
                        ForEach(["All"] + courses, id: \.self) { course in
                            FilterChip(title: course, isSelected: filter == course) { filter = course }
                        }
                    }
                    .padding(.horizontal, Spacing.screen)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -Spacing.screen)
                .padding(.top, 14)
                .padding(.bottom, Spacing.xxs)

                content
            }
            .readableWidth(1100)
            .padding(.bottom, Spacing.xxl)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .onChange(of: courses) { _, newValue in
            if filter != "All" && !newValue.contains(filter) { filter = "All" }
        }
        .confirmationDialog("Delete this problem?", isPresented: .init(
            get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                            titleVisibility: .visible, presenting: pendingDelete) { problem in
            Button("Delete Problem", role: .destructive) {
                SyncService.shared.noteDeleted(problem, folder: account.folder)
                context.delete(problem)
                try? context.save()
                NotificationScheduler.reschedule(context: context)
                SyncService.shared.request(context: context, account: account)
            }
        } message: { _ in
            Text("Its photos and redo history will be removed.")
        }
    }

    @ViewBuilder
    private var content: some View {
        if problems.isEmpty {
            EmptyStateView(systemImage: "tray", title: "No problems yet",
                           message: "Add one from the Today tab.")
        } else if groups.isEmpty {
            EmptyStateView(systemImage: "magnifyingglass", title: "No problems found",
                           message: "Try a different category or search.")
        } else {
            ForEach(groups, id: \.course) { group in
                SectionHeading(title: group.course, detail: "\(group.items.count)")
                    .padding(.top, 25)
                    .padding(.bottom, Spacing.m)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: Metrics.gridMinimum), spacing: Spacing.m)],
                          spacing: Spacing.m) {
                    ForEach(group.items) { problem in card(problem) }
                }
            }
        }
    }

    private func card(_ problem: Problem) -> some View {
        let sourceID = "browse-\(problem.cacheKey)"
        return Button {
            // Practice this one first, then continue with anything due.
            let due = problems.filter { $0.isDue() && $0.persistentModelID != problem.persistentModelID }
                .sorted { $0.nextDue < $1.nextDue }
            onOpen(RedoRequest(queue: [problem] + due, sourceID: sourceID))
        } label: {
            ProblemCard(problem: problem, compact: true)
        }
        .buttonStyle(.pressable)
        .matchedTransitionSource(id: sourceID, in: namespace)
        .contextMenu {
            Button("Delete Problem", systemImage: "trash", role: .destructive) { pendingDelete = problem }
        }
        .accessibilityHint("Practice this problem")
    }

    /// Figma `.search`.
    private var searchField: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Palette.secondary)
            TextField("Search problems", text: $query,
                      prompt: Text("Search problems").foregroundStyle(Palette.tertiary))
                .textStyle(.body)
                .foregroundStyle(Palette.text)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.tertiary)
                }
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, Spacing.m)
        .frame(minHeight: Metrics.search)
        .background(Palette.surface2, in: RoundedRectangle(cornerRadius: Radius.search, style: .continuous))
    }
}

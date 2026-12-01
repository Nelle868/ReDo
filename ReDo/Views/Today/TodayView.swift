import SwiftUI
import SwiftData

/// Figma `Today` screen.
struct TodayView: View {
    let namespace: Namespace.ID
    let onOpen: (RedoRequest) -> Void
    let onAdd: () -> Void
    let onSettings: () -> Void
    let onStreak: () -> Void
    let onToggleTheme: () -> Void

    @Query(sort: \Problem.nextDue) private var problems: [Problem]
    @Query private var attempts: [Attempt]
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        // Read once per render so every section agrees on "now".
        let now = Date.now
        let due = problems.filter { $0.isDue(now: now) }
        let done = DailyGoal.doneToday(attempts, now: now)
        let remaining = DailyGoal.remaining(done: done, dueCount: due.count)
        let upNext = Array(due.prefix(remaining))
        let more = Array(due.dropFirst(remaining))
        let streak = Streak.current(from: attempts, now: now)
        let securedToday = Streak.doneToday(from: attempts, now: now)

        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(streak: streak, securedToday: securedToday, now: now)
                SummaryCard(remaining: remaining,
                            done: min(done, DailyGoal.target),
                            total: DailyGoal.total(done: done, dueCount: due.count),
                            streak: streak,
                            securedToday: securedToday)

                if problems.isEmpty {
                    EmptyStateView(systemImage: "camera.viewfinder",
                                   title: "No problems yet",
                                   message: "Tap + to add a problem you got wrong — from a class, LeetCode, an interview, anywhere.")
                } else {
                    SectionHeading(title: "Up next",
                                   detail: "\(upNext.count) \(upNext.count == 1 ? "problem" : "problems")")
                        .padding(.top, Spacing.section)
                        .padding(.bottom, Spacing.m)
                    if upNext.isEmpty {
                        UpNextDoneCard(goalMet: done >= DailyGoal.target, hasMore: !more.isEmpty)
                    } else {
                        cards(upNext, queue: due)
                    }
                    if !more.isEmpty {
                        SectionHeading(title: "Keep going", detail: "\(more.count) more due")
                            .padding(.top, Spacing.section)
                            .padding(.bottom, Spacing.m)
                        cards(more, queue: due)
                    }
                }
            }
            .readableWidth(1100)
            .padding(.bottom, Metrics.fab + Spacing.xxl)
        }
        .scrollIndicators(.hidden)
        .overlay(alignment: .bottomTrailing) { addButton }
    }

    // MARK: Header (Figma `.large-header`)

    private func header(streak: Int, securedToday: Bool, now: Date) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .bottom) { titleBlock(now); Spacer(minLength: Spacing.s); actions(streak, securedToday) }
            VStack(alignment: .leading, spacing: Spacing.m) { titleBlock(now); actions(streak, securedToday) }
        }
        .padding(.top, Spacing.s)
        .padding(.bottom, 10)
        .frame(minHeight: 83, alignment: .bottom)
    }

    private func titleBlock(_ now: Date) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(now.formatted(.dateTime.weekday(.wide).month(.wide).day()).uppercased())
                .textStyle(.eyebrow)
                .tracking(0.25)
                .foregroundStyle(Palette.accent)
            Text("Today")
                .textStyle(.largeTitle)
                .tracking(-0.9)
                .foregroundStyle(Palette.text)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private func actions(_ streak: Int, _ securedToday: Bool) -> some View {
        HStack(spacing: Spacing.s) {
            Button(action: onStreak) { StreakView(streak: streak, doneToday: securedToday) }
                .buttonStyle(PressableStyle(scale: 0.95))
                .accessibilityHint("Opens stats")
            CircleIconButton(systemName: colorScheme == .dark ? "sun.max" : "moon",
                             label: "Toggle dark mode", action: onToggleTheme)
            CircleIconButton(systemName: "gearshape", label: "Settings", action: onSettings)
        }
        .padding(.bottom, Spacing.xxs)
    }

    // MARK: Cards

    private func cards(_ items: [Problem], queue: [Problem]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: Metrics.gridMinimum), spacing: Spacing.m)],
                  spacing: Spacing.m) {
            ForEach(items) { problem in
                let sourceID = "today-\(problem.cacheKey)"
                Button {
                    let rest = queue.filter { $0.persistentModelID != problem.persistentModelID }
                    onOpen(RedoRequest(queue: [problem] + rest, sourceID: sourceID))
                } label: {
                    ProblemCard(problem: problem)
                }
                .buttonStyle(.pressable)
                .matchedTransitionSource(id: sourceID, in: namespace)
            }
        }
    }

    // MARK: Floating add (Figma `.floating-add`)

    private var addButton: some View {
        Button(action: onAdd) {
            Image(systemName: "plus")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Palette.onAccent)
                .frame(width: Metrics.fab, height: Metrics.fab)
                .background(Palette.accent, in: RoundedRectangle(cornerRadius: Radius.fab, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Radius.fab, style: .continuous)
                    .strokeBorder(Palette.onAccent.opacity(0.22), lineWidth: 0.5))
                .accentShadow(opacity: 0.42, radius: 14, y: 10)
        }
        .buttonStyle(PressableStyle(scale: 0.92))
        .padding(.trailing, 18)
        .padding(.bottom, Spacing.s)
        .accessibilityLabel("Add problem")
    }
}

/// Figma `.summary-card` ("YOUR LITTLE WINS").
struct SummaryCard: View {
    let remaining: Int
    let done: Int
    let total: Int
    let streak: Int
    let securedToday: Bool

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                Text("YOUR LITTLE WINS")
                    .textStyle(.overline)
                    .tracking(1)
                    .opacity(0.74)
                    .padding(.bottom, 5)
                Text("\(remaining) due today")
                    .textStyle(.summaryTitle)
                    .tracking(-0.45)
                    .contentTransition(.numericText())
                Text(subtitle)
                    .textStyle(.caption)
                    .opacity(0.76)
                    .padding(.top, 7)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ProgressRing(done: done, total: total)
        }
        .foregroundStyle(Palette.onAccent)
        .padding(EdgeInsets(top: 21, leading: 20, bottom: 20, trailing: 18))
        .frame(maxWidth: .infinity, minHeight: 130)
        .background {
            ZStack(alignment: .topTrailing) {
                Palette.heroGradient
                Circle().fill(Palette.onAccent.opacity(0.09))
                    .frame(width: 130, height: 130)
                    .offset(x: 48, y: -70)
                Sparkles().padding(.trailing, 92).padding(.top, 23)
            }
            // Decoration only. The circle is offset above the card; clipping hides it
            // but doesn't limit hit testing, so without this it swallowed taps on the
            // header's streak / moon / gear buttons.
            .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous))
        .accentShadow(opacity: 0.24, radius: 15, y: 12)
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        if securedToday { return "\(streak) day streak secured for today." }
        if streak > 0 { return "Redo one problem to keep your \(streak) day streak." }
        return "Redo one problem to start your streak."
    }
}

/// The three white dots in the Figma summary card.
private struct Sparkles: View {
    var body: some View {
        ZStack(alignment: .topTrailing) {
            dot(5).offset(x: -16, y: 0)
            dot(3).offset(x: 0, y: 15)
            dot(4).offset(x: -23, y: 27)
        }
        .frame(width: 30, height: 32, alignment: .topTrailing)
        .accessibilityHidden(true)
    }

    private func dot(_ size: CGFloat) -> some View {
        Circle().fill(Palette.onAccent.opacity(0.62)).frame(width: size, height: size)
    }
}

/// Shown in "Up next" once the daily goal is met or nothing is due.
private struct UpNextDoneCard: View {
    let goalMet: Bool
    let hasMore: Bool

    var body: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: "checkmark")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Palette.accent)
                .frame(width: Metrics.photoIconSmall, height: Metrics.photoIconSmall)
                .background(Palette.accentSoft, in: Circle())
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(goalMet ? "Daily goal done" : "Nothing due right now")
                    .textStyle(.rowTitle)
                    .foregroundStyle(Palette.text)
                Text(goalMet
                     ? (hasMore ? "Want more? The rest are below." : "See you tomorrow.")
                     : "Practice any problem from Browse.")
                    .textStyle(.small)
                    .foregroundStyle(Palette.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.l)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .cardShadow()
    }
}

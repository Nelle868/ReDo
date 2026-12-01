import SwiftUI
import SwiftData

/// Figma `Stats` screen: streak card, best streak, accuracy by class,
/// weakest topics, 7-week redo history.
struct StatsView: View {
    @Query private var attempts: [Attempt]
    @Query private var problems: [Problem]
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        let streak = Streak.current(from: attempts)
        let secured = Streak.doneToday(from: attempts)
        let best = max(StatsSummary.bestStreak(from: attempts), streak)

        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Stats")
                    .textStyle(.largeTitle)
                    .tracking(-0.9)
                    .foregroundStyle(Palette.text)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, Spacing.s)
                    .padding(.bottom, 10)
                    .frame(minHeight: 76, alignment: .bottom)

                if sizeClass == .regular {
                    HStack(alignment: .top, spacing: Spacing.xxl) {
                        VStack(alignment: .leading, spacing: 0) {
                            streakBlock(streak, secured, best)
                            accuracy
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            weakest.padding(.top, -Spacing.xxl)
                            history
                        }
                    }
                } else {
                    streakBlock(streak, secured, best)
                    accuracy
                    weakest
                    history
                }
            }
            .readableWidth(1100)
            .padding(.bottom, Spacing.xxl)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: Streak (Figma `.streak-card` + `.best-streak`)

    private func streakBlock(_ streak: Int, _ secured: Bool, _ best: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 13) {
                Text("\(streak)")
                    .textStyle(.heroNumber)
                    .tracking(-2)
                    .contentTransition(.numericText())
                VStack(alignment: .leading, spacing: 3) {
                    Text("day streak").textStyle(.streakTitle)
                    Text(secured ? "Secured for today"
                         : streak > 0 ? "Complete a redo today" : "Start with one redo today")
                        .textStyle(.caption)
                        .opacity(0.7)
                }
                Spacer(minLength: 0)
                Group {
                    if secured {
                        Image(systemName: "checkmark").font(.system(size: 18, weight: .bold))
                    } else {
                        Image(systemName: "arrow.up").font(.system(size: 18, weight: .semibold))
                    }
                }
                .frame(width: Metrics.streakMark, height: Metrics.streakMark)
                .background(Palette.onAccent.opacity(secured ? 0.22 : 0.15), in: Circle())
            }
            .foregroundStyle(Palette.onAccent)
            .padding(Spacing.xl)
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
            .background {
                ZStack(alignment: .topTrailing) {
                    Palette.heroGradient
                    Circle().fill(Palette.onAccent.opacity(0.09))
                        .frame(width: 90, height: 90).offset(x: 30, y: -48)
                }
                .allowsHitTesting(false)   // decoration; offset circle must not block taps above the card
            }
            .clipShape(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous))
            .accentShadow(opacity: 0.2, radius: 15, y: 12)
            .accessibilityElement(children: .combine)

            (Text("Best streak: ") + Text("\(best)").fontWeight(.bold).foregroundStyle(Palette.text)
             + Text(best == 1 ? " day" : " days"))
                .textStyle(.caption)
                .foregroundStyle(Palette.secondary)
                .padding(.horizontal, Spacing.xs)
        }
    }

    // MARK: Accuracy by class

    private var accuracy: some View {
        let rows = StatsSummary.accuracyByCourse(attempts)
        return VStack(alignment: .leading, spacing: 0) {
            SectionHeading(title: "Accuracy by category", detail: "Last 30 days")
                .padding(.bottom, 18)
            if rows.isEmpty {
                Text("Finish a redo to see your accuracy.")
                    .textStyle(.caption)
                    .foregroundStyle(Palette.secondary)
            } else {
                VStack(spacing: 17) {
                    ForEach(rows) { row in
                        VStack(spacing: 7) {
                            HStack {
                                Text(row.course).fontWeight(.medium).foregroundStyle(Palette.text)
                                Spacer()
                                Text("\(row.percent)%").fontWeight(.semibold).foregroundStyle(Palette.secondary)
                            }
                            .textStyle(.caption)
                            GeometryReader { proxy in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Palette.surface2)
                                    Capsule().fill(Palette.accent)
                                        .frame(width: proxy.size.width * CGFloat(row.percent) / 100)
                                }
                            }
                            .frame(height: Metrics.barTrack)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .padding(18)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.section, style: .continuous))
        .padding(.top, Spacing.xxl)
    }

    // MARK: Weakest topics

    private var weakest: some View {
        let topics = StatsSummary.weakestTopics(problems)
        return VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeading(title: "Weakest topics", detail: "Needs attention")
            VStack(spacing: 0) {
                if topics.isEmpty {
                    Text("Topics you struggle with will show up here.")
                        .textStyle(.caption)
                        .foregroundStyle(Palette.secondary)
                        .frame(maxWidth: .infinity, minHeight: 67, alignment: .leading)
                }
                ForEach(Array(topics.enumerated()), id: \.element.id) { index, topic in
                    if index > 0 { Divider().overlay(Palette.secondary.opacity(0.13)) }
                    HStack(spacing: Spacing.m) {
                        Text("\(index + 1)")
                            .textStyle(.rankNumber)
                            .foregroundStyle(Palette.accent)
                            .frame(width: Metrics.rank, height: Metrics.rank)
                            .background(Palette.accentSoft, in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(topic.topic).textStyle(.rowTitle).foregroundStyle(Palette.text)
                            if !topic.course.isEmpty {
                                Text(topic.course).textStyle(.small).foregroundStyle(Palette.secondary)
                            }
                        }
                        Spacer(minLength: Spacing.s)
                        Text("\(topic.percent)%").textStyle(.calloutStrong).foregroundStyle(Palette.secondary)
                    }
                    .frame(minHeight: 67)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.xxs)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.section, style: .continuous))
        }
        .padding(.top, Spacing.xxl)
    }

    // MARK: Redo history heatmap (7 weeks)

    private var history: some View {
        let levels = StatsSummary.history(attempts)
        return VStack(alignment: .leading, spacing: 0) {
            SectionHeading(title: "Redo history", detail: "7 weeks").padding(.bottom, 18)
            // Figma lays cells out column-first (7 rows, one column per week).
            HStack(spacing: Metrics.heatCell) {
                ForEach(0..<(levels.count / 7), id: \.self) { week in
                    VStack(spacing: Metrics.heatCell) {
                        ForEach(0..<7, id: \.self) { day in
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(heatColor(levels[week * 7 + day]))
                                .aspectRatio(1, contentMode: .fit)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement()
            .accessibilityLabel("Redo history: \(levels.filter { $0 > 0 }.count) active days in the last 7 weeks")

            HStack(spacing: Spacing.xs) {
                Spacer()
                Text("Less")
                ForEach(0..<4) { level in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(heatColor(level))
                        .frame(width: Metrics.heatLegend, height: Metrics.heatLegend)
                }
                Text("More")
            }
            .textStyle(.tag)
            .fontWeight(.regular)
            .foregroundStyle(Palette.secondary)
            .padding(.top, Spacing.m)
            .accessibilityHidden(true)
        }
        .padding(18)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.section, style: .continuous))
        .padding(.top, Spacing.xxl)
    }

    private func heatColor(_ level: Int) -> Color {
        switch level {
        case 1: return Palette.heat1
        case 2: return Palette.heat2
        case 3...: return Palette.accent
        default: return Palette.surface2
        }
    }
}

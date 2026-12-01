import SwiftData
import SwiftUI

/// Figma `.problem-card`: thumbnail, class tag + due label, topic, redo count,
/// plus the mastery badge (section 4.6).
struct ProblemCard: View {
    let problem: Problem
    var compact = false

    var body: some View {
        HStack(spacing: 13) {
            ProblemThumbnail(data: problem.problemImage, cacheKey: problem.cacheKey,
                             text: problem.trimmedProblemText, label: problem.displayCourse,
                             size: compact ? Metrics.thumbCompact : Metrics.thumb)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    if !problem.displayCourse.isEmpty { TagChip(text: problem.displayCourse) }
                    Spacer(minLength: 0)
                    let isDue = problem.isDue()
                    Text(problem.dueLabel())
                        .textStyle(isDue ? .metaStrong : .meta)
                        .foregroundStyle(isDue ? Palette.accent : Palette.secondary)
                        .lineLimit(1)
                }
                Text(problem.displayTopic)
                    .textStyle(.cardTitle)
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.top, 9)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { countLabel; MasteryBadge(problem: problem) }
                    VStack(alignment: .leading, spacing: Spacing.xs) { countLabel; MasteryBadge(problem: problem) }
                }
                .padding(.top, Spacing.xs)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: "chevron.right")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Palette.tertiary)
                .accessibilityHidden(true)
        }
        .padding(EdgeInsets(top: 11, leading: 11, bottom: 11, trailing: 13))
        .frame(maxWidth: .infinity, minHeight: compact ? Metrics.cardCompactMinHeight : Metrics.cardMinHeight)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .cardShadow()
        .accessibilityElement(children: .combine)
    }

    private var countLabel: some View {
        Text(problem.redoCountLabel)
            .textStyle(.small)
            .foregroundStyle(Palette.secondary)
            .lineLimit(1)
    }
}

import SwiftData
import SwiftUI

/// Rank + red/green flag + n/2 progress (section 4.6). Not in Figma; styled like
/// the Figma `.tag` pill (approved by the user).
struct MasteryBadge: View {
    let mastery: Mastery
    let hasRedFlag: Bool
    let progress: Int
    var showsProgress: Bool { mastery != .master && !hasRedFlag }

    init(problem: Problem) {
        mastery = problem.mastery
        hasRedFlag = problem.hasRedFlag
        progress = problem.correctsTowardNext
    }

    init(mastery: Mastery, hasRedFlag: Bool, progress: Int) {
        self.mastery = mastery
        self.hasRedFlag = hasRedFlag
        self.progress = progress
    }

    var body: some View {
        HStack(spacing: Spacing.xs) {
            if hasRedFlag {
                Image(systemName: "flag.fill").foregroundStyle(Palette.danger)
            } else if mastery == .master {
                Image(systemName: "flag.fill").foregroundStyle(Palette.success)
            }
            Text(mastery.label)
            if showsProgress {
                Text("\(progress)/2")
                    .foregroundStyle(Palette.secondary)
                    .monospacedDigit()
            }
        }
        .textStyle(.tag)
        .lineLimit(1)
        .foregroundStyle(foreground)
        .padding(.horizontal, 7)
        .padding(.vertical, Spacing.xs)
        .background(background, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var foreground: Color {
        if hasRedFlag { return Palette.danger }
        switch mastery {
        case .needsWork: return Palette.text
        case .intermediate: return Palette.accent
        case .master: return Palette.success
        }
    }

    private var background: Color {
        if hasRedFlag { return Palette.dangerSoft }
        switch mastery {
        case .needsWork: return Palette.surface2
        case .intermediate: return Palette.accentSoft
        case .master: return Palette.successSoft
        }
    }

    private var accessibilityText: String {
        var parts = [mastery.label]
        if hasRedFlag { parts.append("red flag") }
        if mastery == .master { parts.append("green flag") }
        if showsProgress { parts.append("\(progress) of 2 correct toward next rank") }
        return parts.joined(separator: ", ")
    }
}

#Preview {
    VStack(spacing: 8) {
        MasteryBadge(mastery: .needsWork, hasRedFlag: true, progress: 0)
        MasteryBadge(mastery: .needsWork, hasRedFlag: false, progress: 1)
        MasteryBadge(mastery: .intermediate, hasRedFlag: false, progress: 0)
        MasteryBadge(mastery: .master, hasRedFlag: false, progress: 0)
    }.padding()
}

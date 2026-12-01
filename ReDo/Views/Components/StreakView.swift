import SwiftData
import SwiftUI

/// Figma `.streak-badge`: flame + count + "days". Flame is dimmed until
/// today's streak is secured (section 4.5).
struct StreakView: View {
    let streak: Int
    let doneToday: Bool

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: "flame.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.accent)
                .frame(width: Metrics.streakIcon, height: Metrics.streakIcon)
                .background(Palette.accentSoft, in: Circle())
                .opacity(doneToday ? 1 : 0.45)
                .padding(.trailing, 7)
            Text("\(streak)")
                .textStyle(.badgeNumber)
                .foregroundStyle(Palette.text)
                .contentTransition(.numericText())
                .fixedSize()
            Text(streak == 1 ? "day" : "days")
                .textStyle(.metaStrong)
                .foregroundStyle(Palette.secondary)
                .padding(.leading, 3)
                .padding(.top, 2)
                .fixedSize()
        }
        .padding(.leading, 6)
        .padding(.trailing, 11)
        .frame(minHeight: Metrics.iconButton)
        .background(Palette.headerButton, in: Capsule())
        .shadow(color: Palette.shadow.opacity(0.08), radius: 8, y: 5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(streak) day streak\(doneToday ? ", secured today" : ", not yet done today")")
    }
}

#Preview { HStack { StreakView(streak: 4, doneToday: true); StreakView(streak: 4, doneToday: false) }.padding() }

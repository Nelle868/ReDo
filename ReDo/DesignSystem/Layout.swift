import SwiftUI

/// Spacing scale (pt) from the Figma Make CSS.
enum Spacing {
    static let xxs: CGFloat = 2
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 20
    static let xxl: CGFloat = 24
    static let xxxl: CGFloat = 28
    static let screen: CGFloat = 16          // horizontal screen margin
    static let screenRegular: CGFloat = 32   // iPad / regular width margin
    static let section: CGFloat = 28         // gap before a section heading
}

/// Corner radii from the Figma Make CSS.
enum Radius {
    static let small: CGFloat = 8
    static let thumb: CGFloat = 12
    static let field: CGFloat = 13
    static let grade: CGFloat = 14
    static let search: CGFloat = 15
    static let paper: CGFloat = 16
    static let button: CGFloat = 18
    static let fab: CGFloat = 19
    static let card: CGFloat = 20
    static let section: CGFloat = 22
    static let hero: CGFloat = 24
}

/// Fixed component sizes from the Figma Make CSS.
enum Metrics {
    static let thumb: CGFloat = 94
    static let thumbCompact: CGFloat = 80
    static let cardMinHeight: CGFloat = 116
    static let cardCompactMinHeight: CGFloat = 104
    static let iconButton: CGFloat = 40
    static let closeButton: CGFloat = 38
    static let streakIcon: CGFloat = 28
    static let ring: CGFloat = 76
    static let ringLine: CGFloat = 6
    static let fab: CGFloat = 56
    static let tabIcon: CGFloat = 32
    static let primaryButton: CGFloat = 54
    static let gradeButton: CGFloat = 58
    static let field: CGFloat = 50
    static let search: CGFloat = 42
    static let chip: CGFloat = 34
    static let photoIcon: CGFloat = 48
    static let photoIconSmall: CGFloat = 38
    static let solutionRow: CGFloat = 67
    static let rank: CGFloat = 26
    static let streakMark: CGFloat = 42
    static let completeRing: CGFloat = 98
    static let progressBar: CGFloat = 3
    static let barTrack: CGFloat = 7
    static let heatCell: CGFloat = 5          // gap between heatmap cells
    static let heatLegend: CGFloat = 10
    static let problemArtHeight: CGFloat = 314
    static let photoAreaMinHeight: CGFloat = 188
    static let readableWidth: CGFloat = 720   // max content width on iPad
    static let gridMinimum: CGFloat = 340     // adaptive card grid column
    static let thumbTilt: Double = -0.7       // degrees
    static let tape = CGSize(width: 29, height: 8)
    static let hairline: CGFloat = 1
}

extension View {
    /// Figma `.problem-card` shadow: 0 7 22 rgba(0,0,0,.07)
    func cardShadow() -> some View {
        shadow(color: Palette.shadow.opacity(0.07), radius: 11, y: 7)
    }

    /// Figma accent glow for primary buttons / hero cards.
    func accentShadow(opacity: Double = 0.24, radius: CGFloat = 10, y: CGFloat = 7) -> some View {
        shadow(color: Palette.accentShadow.opacity(opacity), radius: radius, y: y)
    }
}

/// Spring used for press feedback, matching Figma's cubic-bezier(0.2, 0.8, 0.2, 1).
extension Animation {
    static let press = Animation.spring(response: 0.25, dampingFraction: 0.75)
    static let reveal = Animation.spring(response: 0.45, dampingFraction: 0.86)
}

/// Scales a view down while pressed (Figma `:active { transform: scale(...) }`).
struct PressableStyle: ButtonStyle {
    var scale: CGFloat = 0.975
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.press, value: configuration.isPressed)
    }
}

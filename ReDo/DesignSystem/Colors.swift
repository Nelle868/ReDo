import SwiftUI
import UIKit

/// Color tokens from the Figma Make file (`.app-shell` light / `.app-shell.dark`).
/// Views must use these tokens, never raw hex values.
enum Palette {
    // Surfaces & text
    static let background  = Color(light: 0xF5F5F7, dark: 0x0E0E10)
    static let surface     = Color(light: 0xFFFFFF, dark: 0x1C1C1F)
    static let surface2    = Color(light: 0xEAEAEF, dark: 0x29292D)
    static let text        = Color(light: 0x17171C, dark: 0xF7F7F8)
    static let secondary   = Color(light: 0x6C6C75, dark: 0xAAAAB2)
    static let tertiary    = Color(light: 0x9B9BA4, dark: 0x777780)

    // Accent
    static let accent      = Color(hex: 0x4F46E5)
    static let accentSoft  = Color(light: 0xE9E8FF, dark: 0x292651)
    static let onAccent    = Color.white
    /// Figma `.icon-button` / `.streak-badge` fill: surface mixed 8% with accent.
    static let headerButton = Color(light: 0xF6F6FE, dark: 0x1F1E2C)
    static let gradientTop = Color(hex: 0x5C54EA)
    static let gradientEnd = Color(hex: 0x4338CA)

    // "Paper" frame around problem photos
    static let paper       = Color(hex: 0xFBFAF5)
    static let paperInk    = Color(hex: 0x25242A)
    static let paperLabel  = Color(hex: 0x8B8990)
    static let paperLine   = Color(hex: 0xD7D4CA)

    // Verdicts (Figma grade buttons: got / partial / missed). Dark variants keep contrast.
    static let success     = Color(light: 0x157441, dark: 0x6BD69B)
    static let successSoft = Color(light: 0xDFF6E9, dark: 0x163826)
    static let warning     = Color(light: 0x986512, dark: 0xF0C060)
    static let warningSoft = Color(light: 0xFFF0CE, dark: 0x3A2E14)
    static let danger      = Color(light: 0xAD3737, dark: 0xF28B8B)
    static let dangerSoft  = Color(light: 0xFDE4E3, dark: 0x43201F)

    // Heatmap levels (level 0 = surface2, level 3 = accent)
    static let heat1       = Color(light: 0xC7C4FB, dark: 0x3A3590)
    static let heat2       = Color(light: 0x8881ED, dark: 0x6159D9)

    // Overlays
    static let toast       = Color(hex: 0x1A1A1E).opacity(0.88)
    static let cropLabel   = Color(hex: 0x1E1E22).opacity(0.7)
    static let shadow      = Color.black
    static let accentShadow = Color(hex: 0x4F46E5)
    static let ringShadow  = Color(hex: 0x272185)

    static var heroGradient: LinearGradient {
        LinearGradient(stops: [.init(color: gradientTop, location: 0),
                               .init(color: accent, location: 0.62),
                               .init(color: gradientEnd, location: 1)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }

    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .dark ? dark : light))
        })
    }
}

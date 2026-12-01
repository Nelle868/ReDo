import SwiftUI

/// Appearance override for the Figma moon button. `system` follows the device.
enum AppearanceMode: String {
    case system, light, dark

    static let storageKey = "appearance"

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum AppTab: String, CaseIterable, Identifiable {
    case today, browse, stats
    var id: String { rawValue }

    var title: String { rawValue.capitalized }

    var symbol: String {
        switch self {
        case .today: return "calendar.badge.checkmark"
        case .browse: return "list.bullet.rectangle"
        case .stats: return "chart.bar"
        }
    }
}

/// Launch arguments for simulator testing without spending API calls.
enum LaunchOptions {
    static var useFakeGrader: Bool { ProcessInfo.processInfo.arguments.contains("-FakeGrader") }
    /// Debug only: open straight into the test profile (sample problems, no sync).
    static var skipAuth: Bool { ProcessInfo.processInfo.arguments.contains("-SkipAuth") }

    static func makeGrader() throws -> Grading {
        if useFakeGrader { return FakeGrader() }
        return try GeminiGrader()
    }
}

import Foundation
import SwiftData

/// The app pushes a fixed number of redos per day (user decision, 2026-11-30).
/// More can always be done manually.
enum DailyGoal {
    static let target = 2

    /// Distinct problems with a valid (correct/partial/incorrect) attempt today.
    static func doneToday(_ attempts: [Attempt], now: Date = .now,
                          calendar: Calendar = .current) -> Int {
        let ids = attempts
            .filter { $0.verdict != .invalid && calendar.isDate($0.date, inSameDayAs: now) }
            .compactMap { $0.problem?.persistentModelID }
        return Set(ids).count
    }

    /// How many more redos the app still pushes today, given what's due.
    static func remaining(done: Int, dueCount: Int) -> Int {
        max(0, min(dueCount, target - done))
    }

    /// Size of today's goal shown in the progress ring ("done of total").
    static func total(done: Int, dueCount: Int) -> Int {
        min(target, done + dueCount)
    }
}

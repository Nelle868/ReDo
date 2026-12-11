import Foundation

/// Daily streak calculations.
///
/// A day counts toward the streak if it has at least one attempt that
/// ``Attempt/countsForStreak``: one graded ``Verdict/correct`` or
/// ``Verdict/partial``. Days are calendar days in the given calendar.
enum Streak {
    /// Returns the number of consecutive counted days ending today, or ending
    /// yesterday if today doesn't count yet.
    ///
    /// Starting from yesterday when today isn't done keeps the streak from
    /// looking broken until the day is over.
    ///
    /// - Parameters:
    ///   - attempts: The attempts to count. Several on one day count once.
    ///   - calendar: The calendar that defines day boundaries.
    ///   - now: The current date.
    /// - Returns: The streak length in days, or 0 if neither today nor yesterday counts.
    static func current(from attempts: [Attempt],
                        calendar: Calendar = .current,
                        now: Date = .now) -> Int {
        let days = Set(attempts.filter(\.countsForStreak)
                               .map { calendar.startOfDay(for: $0.date) })
        var day = calendar.startOfDay(for: now)
        if !days.contains(day) {
            day = calendar.date(byAdding: .day, value: -1, to: day)!
        }
        var count = 0
        while days.contains(day) {
            count += 1
            day = calendar.date(byAdding: .day, value: -1, to: day)!
        }
        return count
    }

    /// Returns whether today already counts toward the streak.
    ///
    /// - Parameters:
    ///   - attempts: The attempts to check.
    ///   - calendar: The calendar that defines day boundaries.
    ///   - now: The current date.
    /// - Returns: `true` if any attempt on the same day as `now` counts for the streak.
    static func doneToday(from attempts: [Attempt],
                          calendar: Calendar = .current,
                          now: Date = .now) -> Bool {
        attempts.contains { $0.countsForStreak && calendar.isDate($0.date, inSameDayAs: now) }
    }
}

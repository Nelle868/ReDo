import Foundation

enum Streak {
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

    static func doneToday(from attempts: [Attempt],
                          calendar: Calendar = .current,
                          now: Date = .now) -> Bool {
        attempts.contains { $0.countsForStreak && calendar.isDate($0.date, inSameDayAs: now) }
    }
}

import XCTest
@testable import ReDo

@MainActor
final class StreakTests: XCTestCase {
    private let calendar = Calendar.current
    private var now: Date!

    override func setUp() async throws {
        // Fixed "now" at 3 PM local time so day boundaries are unambiguous.
        now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 15))!
    }

    private func daysAgo(_ n: Int, hour: Int = 12) -> Date {
        let day = calendar.date(byAdding: .day, value: -n, to: calendar.startOfDay(for: now))!
        return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)!
    }

    private func attempt(_ verdict: Verdict, daysAgo n: Int, hour: Int = 12) -> Attempt {
        Attempt(image: Data(), verdict: verdict, feedback: "", date: daysAgo(n, hour: hour))
    }

    private func streak(_ attempts: [Attempt]) -> Int {
        Streak.current(from: attempts, calendar: calendar, now: now)
    }

    private func doneToday(_ attempts: [Attempt]) -> Bool {
        Streak.doneToday(from: attempts, calendar: calendar, now: now)
    }

    func testNoAttemptsIsZero() {
        XCTAssertEqual(streak([]), 0)
        XCTAssertFalse(doneToday([]))
    }

    func testCorrectTodayCounts() {
        let attempts = [attempt(.correct, daysAgo: 0)]
        XCTAssertEqual(streak(attempts), 1)
        XCTAssertTrue(doneToday(attempts))
    }

    func testPartialTodayCounts() {
        let attempts = [attempt(.partial, daysAgo: 0)]
        XCTAssertEqual(streak(attempts), 1)
        XCTAssertTrue(doneToday(attempts))
    }

    func testIncorrectAndInvalidDoNotCount() {
        let attempts = [attempt(.incorrect, daysAgo: 0), attempt(.invalid, daysAgo: 0)]
        XCTAssertEqual(streak(attempts), 0)
        XCTAssertFalse(doneToday(attempts))
    }

    func testYesterdaysChainCountsBeforeTodayIsDone() {
        let attempts = [attempt(.correct, daysAgo: 1), attempt(.partial, daysAgo: 2),
                        attempt(.correct, daysAgo: 3)]
        XCTAssertEqual(streak(attempts), 3)
        XCTAssertFalse(doneToday(attempts))
    }

    func testTodayExtendsChain() {
        let attempts = [attempt(.correct, daysAgo: 0), attempt(.correct, daysAgo: 1),
                        attempt(.correct, daysAgo: 2)]
        XCTAssertEqual(streak(attempts), 3)
    }

    func testGapDayResetsStreak() {
        let attempts = [attempt(.correct, daysAgo: 0), attempt(.correct, daysAgo: 1),
                        // gap at 2 days ago
                        attempt(.correct, daysAgo: 3), attempt(.correct, daysAgo: 4)]
        XCTAssertEqual(streak(attempts), 2)
    }

    func testMissingYesterdayAndTodayIsZero() {
        let attempts = [attempt(.correct, daysAgo: 2), attempt(.correct, daysAgo: 3)]
        XCTAssertEqual(streak(attempts), 0)
    }

    func testOnlyIncorrectOnADayBreaksChain() {
        let attempts = [attempt(.correct, daysAgo: 0), attempt(.incorrect, daysAgo: 1),
                        attempt(.correct, daysAgo: 2)]
        XCTAssertEqual(streak(attempts), 1)
    }

    func testMultipleAttemptsSameDayCountOnce() {
        let attempts = [attempt(.correct, daysAgo: 0, hour: 8), attempt(.partial, daysAgo: 0, hour: 9),
                        attempt(.correct, daysAgo: 0, hour: 14), attempt(.correct, daysAgo: 1, hour: 1),
                        attempt(.correct, daysAgo: 1, hour: 23)]
        XCTAssertEqual(streak(attempts), 2)
    }
}

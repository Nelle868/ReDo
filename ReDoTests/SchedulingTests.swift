import XCTest
import SwiftData
@testable import ReDo

@MainActor
final class SchedulingTests: XCTestCase {
    private var context: ModelContext!
    private var problem: Problem!

    override func setUp() async throws {
        context = try TestSupport.makeContext()
        problem = TestSupport.makeProblem(in: context)
    }

    override func tearDown() async throws {
        problem = nil
        context = nil
    }

    /// Whole days from now until `nextDue` (record() uses `.now`, so allow for clock drift).
    private func daysUntilDue() -> Int {
        let seconds = problem.nextDue.timeIntervalSinceNow
        return Int((seconds / 86_400).rounded())
    }

    func testNewProblemIsDueTomorrow() {
        XCTAssertEqual(problem.intervalDays, 1)
        XCTAssertEqual(problem.redoCount, 0)
        XCTAssertEqual(daysUntilDue(), 1)
    }

    func testCorrectDoublesWithMinimumOfThree() {
        problem.record(.correct)
        XCTAssertEqual(problem.intervalDays, 3)       // max(3, 1*2)
        XCTAssertEqual(daysUntilDue(), 3)
        problem.record(.correct)
        XCTAssertEqual(problem.intervalDays, 6)
        problem.record(.correct)
        XCTAssertEqual(problem.intervalDays, 12)
        XCTAssertEqual(daysUntilDue(), 12)
        XCTAssertEqual(problem.redoCount, 3)
    }

    func testPartialKeepsIntervalWithMinimumOfOne() {
        problem.record(.partial)
        XCTAssertEqual(problem.intervalDays, 1)
        XCTAssertEqual(daysUntilDue(), 1)

        problem.record(.correct)                       // 3
        problem.record(.partial)
        XCTAssertEqual(problem.intervalDays, 3)
        XCTAssertEqual(daysUntilDue(), 3)
        XCTAssertEqual(problem.redoCount, 3)
    }

    func testIncorrectResetsToOneDay() {
        problem.record(.correct)
        problem.record(.correct)                       // 6
        problem.record(.incorrect)
        XCTAssertEqual(problem.intervalDays, 1)
        XCTAssertEqual(daysUntilDue(), 1)
        XCTAssertEqual(problem.redoCount, 3)
    }

    func testInvalidChangesNothing() {
        problem.record(.correct)
        let snapshot = (problem.intervalDays, problem.nextDue, problem.redoCount)
        problem.record(.invalid)
        XCTAssertEqual(problem.intervalDays, snapshot.0)
        XCTAssertEqual(problem.nextDue, snapshot.1)
        XCTAssertEqual(problem.redoCount, snapshot.2)
    }
}

import XCTest
import SwiftData
@testable import ReDo

@MainActor
final class MasteryTests: XCTestCase {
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

    private func assertState(_ mastery: Mastery, redFlag: Bool, progress: Int,
                             file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(problem.mastery, mastery, "rank", file: file, line: line)
        XCTAssertEqual(problem.hasRedFlag, redFlag, "red flag", file: file, line: line)
        XCTAssertEqual(problem.hasGreenFlag, mastery == .master, "green flag", file: file, line: line)
        XCTAssertEqual(problem.correctsTowardNext, progress, "progress", file: file, line: line)
    }

    private func reachIntermediate() {
        problem.record(.correct)
        problem.record(.correct)
    }

    private func reachMaster() {
        reachIntermediate()
        problem.record(.correct)
        problem.record(.correct)
    }

    // 1
    func testNewProblemStartsAtNeedsWork() {
        assertState(.needsWork, redFlag: false, progress: 0)
        XCTAssertFalse(problem.hasGreenFlag)
        XCTAssertTrue(problem.showsProgress)
    }

    // 2
    func testTwoCorrectsPromoteToIntermediate() {
        problem.record(.correct)
        assertState(.needsWork, redFlag: false, progress: 1)
        problem.record(.correct)
        assertState(.intermediate, redFlag: false, progress: 0)
    }

    // 3
    func testIncorrectOnNewAddsRedFlag() {
        problem.record(.incorrect)
        assertState(.needsWork, redFlag: true, progress: 0)
        XCTAssertFalse(problem.showsProgress)
    }

    // 4
    func testCorrectRemovesRedFlagWithoutCountingTowardPromotion() {
        problem.record(.incorrect)
        problem.record(.correct)
        assertState(.needsWork, redFlag: false, progress: 0)
        problem.record(.correct)
        assertState(.needsWork, redFlag: false, progress: 1)
        problem.record(.correct)
        assertState(.intermediate, redFlag: false, progress: 0)
    }

    // 5
    func testIncorrectWhileRedFlaggedStaysFlagged() {
        problem.record(.incorrect)
        problem.record(.incorrect)
        assertState(.needsWork, redFlag: true, progress: 0)
    }

    // 6
    func testIncorrectWithProgressAddsRedFlagAndResets() {
        problem.record(.correct)
        problem.record(.incorrect)
        assertState(.needsWork, redFlag: true, progress: 0)
    }

    // 7
    func testIntermediateIncorrectDemotesWithoutRedFlag() {
        reachIntermediate()
        problem.record(.incorrect)
        assertState(.needsWork, redFlag: false, progress: 0)
    }

    // 8
    func testIntermediateTwoCorrectsPromoteToMaster() {
        reachIntermediate()
        problem.record(.correct)
        assertState(.intermediate, redFlag: false, progress: 1)
        problem.record(.correct)
        assertState(.master, redFlag: false, progress: 0)
        XCTAssertTrue(problem.hasGreenFlag)
        XCTAssertFalse(problem.showsProgress)
    }

    // 9
    func testMasterIncorrectDemotesThenRecovers() {
        reachMaster()
        problem.record(.incorrect)
        assertState(.intermediate, redFlag: false, progress: 0)
        problem.record(.correct)
        assertState(.intermediate, redFlag: false, progress: 1)
        problem.record(.correct)
        assertState(.master, redFlag: false, progress: 0)
    }

    // 10
    func testMasterCorrectStaysMaster() {
        reachMaster()
        problem.record(.correct)
        assertState(.master, redFlag: false, progress: 0)
    }

    // 11
    func testFourCorrectsReachMasterOnlyOnTheFourth() {
        for _ in 1...3 {
            problem.record(.correct)
            XCTAssertNotEqual(problem.mastery, .master)
        }
        problem.record(.correct)
        assertState(.master, redFlag: false, progress: 0)
    }

    // 12
    func testPartialAndInvalidNeverChangeMastery() {
        let setups: [(String, () -> Void)] = [
            ("new", {}),
            ("progress 1", { self.problem.record(.correct) }),
            ("red flag", { self.problem.record(.incorrect) }),
            ("intermediate", { self.reachIntermediate() }),
            ("intermediate progress 1", { self.reachIntermediate(); self.problem.record(.correct) }),
            ("master", { self.reachMaster() }),
        ]
        for (name, setup) in setups {
            for verdict in [Verdict.partial, .invalid] {
                problem = TestSupport.makeProblem(in: context)
                setup()
                let before = (problem.mastery, problem.hasRedFlag, problem.correctsTowardNext)
                problem.record(verdict)
                XCTAssertEqual(problem.mastery, before.0, "\(name) + \(verdict)")
                XCTAssertEqual(problem.hasRedFlag, before.1, "\(name) + \(verdict)")
                XCTAssertEqual(problem.correctsTowardNext, before.2, "\(name) + \(verdict)")
            }
        }
    }

    func testInvalidDoesNotChangeSchedule() {
        problem.record(.correct)
        let interval = problem.intervalDays
        let due = problem.nextDue
        let count = problem.redoCount
        problem.record(.invalid)
        XCTAssertEqual(problem.intervalDays, interval)
        XCTAssertEqual(problem.nextDue, due)
        XCTAssertEqual(problem.redoCount, count)
    }
}

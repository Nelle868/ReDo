import XCTest
import SwiftData
@testable import ReDo

@MainActor
final class AppLogicTests: XCTestCase {
    private let calendar = Calendar.current
    private var now: Date { calendar.date(bySettingHour: 15, minute: 0, second: 0, of: .now)! }

    private func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: now)! }

    private func attempt(_ verdict: Verdict, on date: Date, for problem: Problem, in context: ModelContext) -> Attempt {
        let attempt = Attempt(image: Data(), verdict: verdict, feedback: "", date: date)
        attempt.problem = problem
        context.insert(attempt)
        return attempt
    }

    // MARK: Daily goal (2 per day)

    func testDailyGoalCountsDistinctValidProblemsToday() throws {
        let context = try TestSupport.makeContext()
        let a = TestSupport.makeProblem(in: context)
        let b = TestSupport.makeProblem(in: context)
        let attempts = [
            attempt(.correct, on: now, for: a, in: context),
            attempt(.incorrect, on: now, for: a, in: context),   // same problem counts once
            attempt(.invalid, on: now, for: b, in: context),     // invalid doesn't count
            attempt(.partial, on: day(-1), for: b, in: context), // yesterday doesn't count
        ]
        XCTAssertEqual(DailyGoal.doneToday(attempts, now: now), 1)
    }

    func testDailyGoalRemainingAndTotal() {
        XCTAssertEqual(DailyGoal.remaining(done: 0, dueCount: 5), 2)
        XCTAssertEqual(DailyGoal.remaining(done: 1, dueCount: 5), 1)
        XCTAssertEqual(DailyGoal.remaining(done: 2, dueCount: 5), 0)
        XCTAssertEqual(DailyGoal.remaining(done: 0, dueCount: 1), 1)
        XCTAssertEqual(DailyGoal.total(done: 0, dueCount: 1), 1)
        XCTAssertEqual(DailyGoal.total(done: 1, dueCount: 4), 2)
        XCTAssertEqual(DailyGoal.total(done: 3, dueCount: 0), 2)
    }

    // MARK: Due

    func testDueIsEndOfTodayInclusive() throws {
        let context = try TestSupport.makeContext()
        let problem = TestSupport.makeProblem(in: context)
        problem.nextDue = calendar.date(bySettingHour: 23, minute: 30, second: 0, of: now)!
        XCTAssertTrue(problem.isDue(now: now))
        problem.nextDue = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        XCTAssertFalse(problem.isDue(now: now))
        XCTAssertEqual(problem.dueLabel(now: now), "Tomorrow")
    }

    // MARK: Stats

    func testBestStreak() throws {
        let context = try TestSupport.makeContext()
        let p = TestSupport.makeProblem(in: context)
        let attempts = [-10, -9, -8, -5, -4, -1, 0].map { attempt(.correct, on: day($0), for: p, in: context) }
            + [attempt(.incorrect, on: day(-7), for: p, in: context)]
        XCTAssertEqual(StatsSummary.bestStreak(from: attempts), 3)
    }

    func testAccuracyScoresPartialAsHalfAndSkipsInvalidAndOld() throws {
        let context = try TestSupport.makeContext()
        let p = TestSupport.makeProblem(in: context)
        let attempts = [
            attempt(.correct, on: now, for: p, in: context),
            attempt(.partial, on: now, for: p, in: context),
            attempt(.incorrect, on: now, for: p, in: context),
            attempt(.invalid, on: now, for: p, in: context),
            attempt(.incorrect, on: day(-40), for: p, in: context),
        ]
        let rows = StatsSummary.accuracyByCourse(attempts, now: now)
        XCTAssertEqual(rows, [.init(course: "CS 189", percent: 50)])
    }

    func testHistoryLevelsCapAtThree() throws {
        let context = try TestSupport.makeContext()
        let p = TestSupport.makeProblem(in: context)
        let attempts = (0..<5).map { _ in attempt(.correct, on: now, for: p, in: context) }
            + [attempt(.invalid, on: day(-1), for: p, in: context)]
        let levels = StatsSummary.history(attempts, now: now)
        XCTAssertEqual(levels.count, 49)
        XCTAssertEqual(levels.last, 3)
        XCTAssertEqual(levels[47], 0)
    }

    // MARK: Accounts & storage

    func testAccountValidation() {
        XCTAssertNoThrow(try AccountService.validate(username: "oski_bear.1"))
        XCTAssertThrowsError(try AccountService.validate(username: "ab"))
        XCTAssertThrowsError(try AccountService.validate(username: "has space"))
        XCTAssertNoThrow(try AccountService.validate(email: "a@berkeley.edu"))
        XCTAssertThrowsError(try AccountService.validate(email: "nope"))
        XCTAssertThrowsError(try AccountService.validate(password: "short"))
    }

    func testPhotoBytesCountsProblemAndSolutionOnly() throws {
        let context = try TestSupport.makeContext()
        let p = TestSupport.makeProblem(in: context)    // 1 + 1 bytes
        _ = attempt(.correct, on: now, for: p, in: context)
        XCTAssertEqual(LocalStore.photoBytes([p]), 2)
    }

    func testRecordMarksProblemForUpload() throws {
        let context = try TestSupport.makeContext()
        let p = TestSupport.makeProblem(in: context)
        p.needsUpload = false
        p.record(.invalid)
        XCTAssertTrue(p.needsUpload)
    }

    func testProblemRowRoundTrip() throws {
        let context = try TestSupport.makeContext()
        let p = TestSupport.makeProblem(in: context)
        p.record(.correct)
        let row = ProblemRow(p, folder: "abc")
        XCTAssertEqual(row.problemPath, "abc/\(p.remoteID.uuidString.lowercased())-problem.jpg")

        let copy = TestSupport.makeProblem(in: context)
        row.apply(to: copy)
        XCTAssertEqual(copy.correctsTowardNext, 1)
        XCTAssertEqual(copy.intervalDays, p.intervalDays)
        XCTAssertFalse(copy.needsUpload)
    }
}

@MainActor
final class RedoPhotoRetentionTests: XCTestCase {
    func testGradedRedoPhotoIsNotStoredButSolutionIs() async throws {
        let context = try TestSupport.makeContext()
        let problem = TestSupport.makeProblem(in: context)
        let session = RedoSession(problem: problem, makeGrader: { FakeGrader() })
        session.attemptImage = Data([9, 9, 9])

        await session.submit(context: context)

        XCTAssertEqual(problem.attempts.count, 1)
        XCTAssertTrue(problem.attempts[0].image.isEmpty)
        XCTAssertEqual(problem.attempts[0].verdict, .correct)
        XCTAssertEqual(problem.solutionImage, Data([2]))
        XCTAssertEqual(problem.problemImage, Data([1]))
    }

    func testInvalidRedoPhotoIsNotStoredEither() async throws {
        let context = try TestSupport.makeContext()
        let problem = TestSupport.makeProblem(in: context)
        let grader = FakeGrader(result: GradeResult(verdict: .invalid, feedback: "Blank page."))
        let session = RedoSession(problem: problem, makeGrader: { grader })
        session.attemptImage = Data([9])

        await session.submit(context: context)

        XCTAssertTrue(problem.attempts[0].image.isEmpty)
        XCTAssertNil(session.attemptImage)
        XCTAssertFalse(session.canRevealSolution)
    }

    func testPurgeClearsOldAttemptPhotosOnly() throws {
        let context = try TestSupport.makeContext()
        let problem = TestSupport.makeProblem(in: context)
        let attempt = Attempt(image: Data([7, 7]), verdict: .partial, feedback: "")
        attempt.problem = problem
        context.insert(attempt)

        LocalStore.purgeAttemptPhotos(context)

        XCTAssertTrue(attempt.image.isEmpty)
        XCTAssertEqual(attempt.verdict, .partial)
        XCTAssertEqual(problem.solutionImage, Data([2]))
    }
}

final class ReminderTests: XCTestCase {
    func testReminderCountFollowsDailyGoal() {
        XCTAssertEqual(NotificationScheduler.reminderCount(doneToday: 0), 2)
        XCTAssertEqual(NotificationScheduler.reminderCount(doneToday: 1), 1)
        XCTAssertEqual(NotificationScheduler.reminderCount(doneToday: 2), 0)
        XCTAssertEqual(NotificationScheduler.reminderCount(doneToday: 5), 0)
    }

    func testReminderMessage() {
        XCTAssertEqual(NotificationScheduler.message(count: 2), "2 problems to redo today")
        XCTAssertEqual(NotificationScheduler.message(count: 1), "1 problem to redo today")
    }
}

@MainActor
final class LocalStoreTests: XCTestCase {
    private let ownerKey = "localStoreOwner"

    override func setUp() {
        UserDefaults.standard.removeObject(forKey: ownerKey)
    }

    func testNewAccountStartsBlankEvenWithUnownedDeviceData() throws {
        let context = try TestSupport.makeContext()
        _ = TestSupport.makeProblem(in: context)        // data from before any sign-in
        LocalStore.claim(for: UUID(), context: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Problem>()), 0)
    }

    func testSameAccountKeepsItsData() throws {
        let context = try TestSupport.makeContext()
        let user = UUID()
        LocalStore.claim(for: user, context: context)
        _ = TestSupport.makeProblem(in: context)
        try context.save()
        LocalStore.claim(for: user, context: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Problem>()), 1)
    }

    func testDifferentAccountWipesPreviousData() throws {
        let context = try TestSupport.makeContext()
        LocalStore.claim(for: UUID(), context: context)
        _ = TestSupport.makeProblem(in: context)
        try context.save()
        LocalStore.claim(for: UUID(), context: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Problem>()), 0)
    }

    func testRemoveSampleDataKeepsRealProblems() throws {
        let context = try TestSupport.makeContext()
        let sample = TestSupport.makeProblem(in: context)
        let real = TestSupport.makeProblem(in: context)
        for (problem, feedback) in [(sample, LocalStore.sampleFeedbackMarker), (real, "Check the sign in step 2.")] {
            let attempt = Attempt(image: Data(), verdict: .correct, feedback: feedback)
            attempt.problem = problem
            context.insert(attempt)
        }
        try context.save()

        XCTAssertEqual(LocalStore.removeSampleData(context, folder: nil), 1)
        let left = try context.fetch(FetchDescriptor<Problem>())
        XCTAssertEqual(left.count, 1)
        XCTAssertEqual(left.first?.persistentModelID, real.persistentModelID)
    }
}

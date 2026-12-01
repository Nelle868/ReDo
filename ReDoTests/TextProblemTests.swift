import XCTest
import SwiftData
@testable import ReDo

/// Records what it was asked to grade.
private final class CapturingGrader: Grading, @unchecked Sendable {
    var problem: GradingContent?, solution: GradingContent?, attempt: GradingContent?
    var result = GradeResult(verdict: .correct, feedback: "ok")
    func grade(problem: GradingContent, solution: GradingContent,
               attempt: GradingContent) async throws -> GradeResult {
        self.problem = problem; self.solution = solution; self.attempt = attempt
        return result
    }
}

@MainActor
final class TextProblemTests: XCTestCase {
    func testProblemNeedsProblemAndSolutionAsPhotoOrText() {
        XCTAssertTrue(Problem.isComplete(problemImage: Data([1]), problemText: "", solutionImage: Data([2]), solutionText: ""))
        XCTAssertTrue(Problem.isComplete(problemImage: nil, problemText: "Two sum", solutionImage: nil, solutionText: "def f(): pass"))
        XCTAssertTrue(Problem.isComplete(problemImage: Data([1]), problemText: "", solutionImage: nil, solutionText: "code"))
        XCTAssertFalse(Problem.isComplete(problemImage: nil, problemText: "  \n", solutionImage: Data([2]), solutionText: ""))
        XCTAssertFalse(Problem.isComplete(problemImage: Data([1]), problemText: "", solutionImage: Data(), solutionText: ""))
    }

    func testLinkURL() throws {
        let context = try TestSupport.makeContext()
        let p = TestSupport.makeProblem(in: context)
        p.link = "leetcode.com/problems/x"
        XCTAssertEqual(p.linkURL?.absoluteString, "https://leetcode.com/problems/x")
        p.link = "javascript:alert(1)"
        XCTAssertNil(p.linkURL)
        p.link = ""
        XCTAssertNil(p.linkURL)
    }

    func testCodeCleanupUndoesSmartPunctuation() {
        XCTAssertEqual(TextCleanup.code("\nprint(\u{201C}hi\u{201D}, \u{2018}x\u{2019})\n\tpass\n"),
                       "print(\"hi\", 'x')\n    pass")
    }

    func testGradingContentTreatsEmptyAsMissing() {
        XCTAssertTrue(GradingContent(image: Data(), text: "  ").isEmpty)
        XCTAssertNil(GradingContent(image: Data(), text: "x").image)
    }

    func testGeminiPartsIncludeTextAndImagesInOrder() {
        let parts = GeminiGrader.parts(problem: GradingContent(text: "Two sum"),
                                       solution: GradingContent(text: "def f(): ..."),
                                       attempt: GradingContent(image: Data([0xFF, 0xD8])))
        let texts = parts.compactMap { $0["text"] as? String }
        XCTAssertTrue(texts[0].contains("LeetCode"))
        XCTAssertEqual(Array(texts.dropFirst()), ["=== PROBLEM ===", "Two sum", "=== REFERENCE SOLUTION ===",
                                                  "def f(): ...", "=== ATTEMPT ==="])
        XCTAssertNotNil(parts.last?["inlineData"])
    }

    func testTypedAnswerIsGradedAsTextAndPhotoIsIgnored() async throws {
        let context = try TestSupport.makeContext()
        let p = Problem(problemImage: Data(), solutionImage: Data(), course: "LeetCode", topic: "Hash maps",
                        missReason: "", problemText: "Two sum", solutionText: "def f(): ...")
        context.insert(p)
        let grader = CapturingGrader()
        let session = RedoSession(problem: p, makeGrader: { grader })
        session.attemptImage = Data([1])        // stale photo from before switching modes
        session.isTypingAnswer = true
        XCTAssertFalse(session.hasAttempt)
        session.attemptText = "def g(): return 1"
        XCTAssertTrue(session.hasAttempt)

        await session.submit(context: context)

        XCTAssertEqual(grader.problem, GradingContent(text: "Two sum"))
        XCTAssertEqual(grader.solution, GradingContent(text: "def f(): ..."))
        XCTAssertEqual(grader.attempt, GradingContent(text: "def g(): return 1"))
        XCTAssertTrue(session.canRevealSolution)
    }

    func testInvalidTypedAnswerKeepsTextForEditing() async throws {
        let context = try TestSupport.makeContext()
        let p = TestSupport.makeProblem(in: context)
        let grader = CapturingGrader()
        grader.result = GradeResult(verdict: .invalid, feedback: "That's the reference solution.")
        let session = RedoSession(problem: p, makeGrader: { grader })
        session.isTypingAnswer = true
        session.attemptText = "copied"
        await session.submit(context: context)
        XCTAssertEqual(session.attemptText, "copied")
        XCTAssertFalse(session.canRevealSolution)
    }

    func testTextProblemRowHasNoPhotoPathsAndRoundTrips() throws {
        let context = try TestSupport.makeContext()
        let p = Problem(problemImage: Data(), solutionImage: Data([2]), course: "LeetCode", topic: "Graphs",
                        missReason: "", problemText: "BFS it", solutionText: "", link: "leetcode.com")
        context.insert(p)
        let row = ProblemRow(p, folder: "u")
        XCTAssertNil(row.problemPath)
        XCTAssertNotNil(row.solutionPath)

        let json = try JSONEncoder().encode(row)
        let decoded = try JSONDecoder().decode(ProblemRow.self, from: json)
        let copy = TestSupport.makeProblem(in: context)
        decoded.apply(to: copy)
        XCTAssertEqual(copy.problemText, "BFS it")
        XCTAssertEqual(copy.link, "leetcode.com")
    }
}

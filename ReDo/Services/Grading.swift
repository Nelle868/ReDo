import Foundation

/// The outcome of grading one redo attempt.
///
/// ``GeminiGrader`` decodes this from the JSON text that Gemini returns.
struct GradeResult: Decodable {
    /// How the attempt was judged.
    let verdict: Verdict
    /// One or two sentences from the grader. When the attempt isn't correct,
    /// it points to the first mistake.
    let feedback: String
}

/// One side of a grading request: a photo, text (problem statement, code,
/// written work), or both. Empty values mean "not provided".
struct GradingContent: Sendable, Equatable {
    var image: Data?
    var text: String

    init(image: Data? = nil, text: String = "") {
        self.image = (image?.isEmpty ?? true) ? nil : image
        self.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isEmpty: Bool { image == nil && text.isEmpty }
}

/// A type that grades a redo attempt against a problem and its reference solution.
///
/// ``RedoSession`` depends on this protocol rather than on a concrete grader, so
/// ``GeminiGrader`` can be swapped for ``FakeGrader`` in tests, previews and
/// simulator runs.
protocol Grading {
    /// Grades an attempt.
    ///
    /// - Parameters:
    ///   - problem: The problem as it was saved: a photo, text, or both.
    ///   - solution: The saved reference solution.
    ///   - attempt: The user's redo: a photo or typed text.
    /// - Returns: The verdict and feedback.
    /// - Throws: An error if the attempt couldn't be graded.
    func grade(problem: GradingContent, solution: GradingContent,
               attempt: GradingContent) async throws -> GradeResult
}

/// A grader that makes no network calls and always returns the same result.
///
/// Used by unit tests, SwiftUI previews, and the `-FakeGrader` launch argument.
struct FakeGrader: Grading {
    /// The result every call returns. Defaults to ``Verdict/correct`` with the
    /// feedback "Looks right."
    var result = GradeResult(verdict: .correct, feedback: "Looks right.")

    /// Waits 600 milliseconds, then returns ``result``. The inputs are ignored.
    ///
    /// - Parameters:
    ///   - problem: Ignored.
    ///   - solution: Ignored.
    ///   - attempt: Ignored.
    /// - Returns: ``result``.
    /// - Throws: `CancellationError` if the task is cancelled during the wait.
    func grade(problem: GradingContent, solution: GradingContent,
               attempt: GradingContent) async throws -> GradeResult {
        try await Task.sleep(for: .milliseconds(600))
        return result
    }
}

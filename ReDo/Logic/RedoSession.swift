import Foundation
import SwiftData

/// The state of one redo of one problem, from the user's answer through grading.
///
/// The view supplies an answer, either a photo in ``attemptImage`` or typed text
/// in ``attemptText``, then calls ``submit(context:)``. The solution may be shown
/// only when ``canRevealSolution`` is `true`.
@MainActor
@Observable
final class RedoSession {
    /// Where the redo is in the grading flow.
    enum Phase {
        /// The user is working on an answer. This is the starting phase.
        case attempting
        /// The answer has been sent to the grader and the result hasn't arrived.
        case grading
        /// The grader returned ``Verdict/correct``, ``Verdict/partial`` or
        /// ``Verdict/incorrect``. The solution can be revealed.
        case graded(GradeResult)      // valid verdict: reveal solution
        /// The grader returned ``Verdict/invalid``, with this feedback. The
        /// solution stays hidden and the user can answer again.
        case rejected(String)         // invalid: keep solution hidden, allow retake
        /// Grading threw an error, with this message. Nothing was saved and the
        /// answer is kept so the user can retry.
        case failed(String)           // network/rate limit: keep photo, allow retry
    }

    /// The current phase. Starts at ``Phase/attempting``.
    var phase: Phase = .attempting
    /// A photo of the user's answer. It is kept in memory only and is never saved.
    var attemptImage: Data?
    /// The user's typed answer, such as code or written work.
    var attemptText = ""             // typed answer (code, written work)
    /// Whether the user is answering by typing rather than with a photo.
    ///
    /// Only the answer for the current mode is graded: ``attemptText`` when
    /// `true`, ``attemptImage`` when `false`.
    var isTypingAnswer = false       // answering by typing instead of a photo

    /// Whether there's an answer to grade in the current mode.
    ///
    /// When typing, the text must contain more than whitespace. Otherwise
    /// ``attemptImage`` must be set.
    var hasAttempt: Bool {
        isTypingAnswer ? !attemptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                       : attemptImage != nil
    }
    /// The problem being redone.
    let problem: Problem
    private let makeGrader: () throws -> Grading

    /// Creates a session for one problem.
    ///
    /// - Parameters:
    ///   - problem: The problem to redo.
    ///   - makeGrader: Creates the grader. It's called once per
    ///     ``submit(context:)``, and an error it throws is handled like a
    ///     grading error. Defaults to ``GeminiGrader``.
    init(problem: Problem, makeGrader: @escaping () throws -> Grading = { try GeminiGrader() }) {
        self.problem = problem
        self.makeGrader = makeGrader
    }

    /// Whether the solution may be shown: `true` only in the ``Phase/graded(_:)`` phase.
    var canRevealSolution: Bool {
        if case .graded = phase { return true }
        return false
    }

    /// Grades the current answer, records the result, and updates ``phase``.
    ///
    /// Does nothing if ``hasAttempt`` is `false`. Otherwise it cleans up
    /// ``attemptText`` (undoing smart punctuation, trimming surrounding blank
    /// lines and turning tabs into four spaces), moves to ``Phase/grading``, and
    /// sends the problem, the saved solution and the answer to the grader.
    ///
    /// When the grader returns a result, the method inserts an ``Attempt`` with
    /// the verdict and feedback but no photo, calls ``Problem/record(_:)``, and
    /// saves the context, ignoring any save error. Then:
    /// - For ``Verdict/invalid``, it clears ``attemptImage`` (typed text is
    ///   kept) and moves to ``Phase/rejected(_:)``.
    /// - For any other verdict, it moves to ``Phase/graded(_:)``.
    ///
    /// If creating the grader or grading throws, it moves to
    /// ``Phase/failed(_:)`` with the error's description. No attempt is saved,
    /// and the answer is kept.
    ///
    /// - Parameter context: The model context to insert the attempt into and save.
    func submit(context: ModelContext) async {
        guard hasAttempt else { return }
        attemptText = TextCleanup.code(attemptText)
        phase = .grading
        do {
            let result = try await makeGrader().grade(
                problem: GradingContent(image: problem.problemImage, text: problem.problemText),
                solution: GradingContent(image: problem.solutionImage, text: problem.solutionText),
                attempt: isTypingAnswer ? GradingContent(text: attemptText)
                                        : GradingContent(image: attemptImage))
            // Redo photos are deleted once graded (user decision, 2026-11-30):
            // only the verdict and feedback are saved. The photo lives in memory
            // for this screen only. The problem's own solution photo is never touched.
            let attempt = Attempt(image: Data(),
                                  verdict: result.verdict,
                                  feedback: result.feedback)
            attempt.problem = problem
            context.insert(attempt)
            problem.record(result.verdict)
            try? context.save()
            if result.verdict == .invalid {
                self.attemptImage = nil   // retake the photo; typed text stays so it can be fixed
                phase = .rejected(result.feedback)
            } else {
                phase = .graded(result)
            }
        } catch {
            phase = .failed(error.localizedDescription)   // attemptImage kept for retry
        }
    }
}

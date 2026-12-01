import Foundation
import SwiftData

@MainActor
@Observable
final class RedoSession {
    enum Phase {
        case attempting
        case grading
        case graded(GradeResult)      // valid verdict: reveal solution
        case rejected(String)         // invalid: keep solution hidden, allow retake
        case failed(String)           // network/rate limit: keep photo, allow retry
    }

    var phase: Phase = .attempting
    var attemptImage: Data?
    var attemptText = ""             // typed answer (code, written work)
    var isTypingAnswer = false       // answering by typing instead of a photo

    /// Something to grade: a photo of the work or a typed answer.
    /// Only the current mode's answer counts: typed text or the photo.
    var hasAttempt: Bool {
        isTypingAnswer ? !attemptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                       : attemptImage != nil
    }
    let problem: Problem
    private let makeGrader: () throws -> Grading

    init(problem: Problem, makeGrader: @escaping () throws -> Grading = { try GeminiGrader() }) {
        self.problem = problem
        self.makeGrader = makeGrader
    }

    var canRevealSolution: Bool {
        if case .graded = phase { return true }
        return false
    }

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

import Foundation

struct GradeResult: Decodable {
    let verdict: Verdict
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

protocol Grading {
    func grade(problem: GradingContent, solution: GradingContent,
               attempt: GradingContent) async throws -> GradeResult
}

// For tests and SwiftUI previews
struct FakeGrader: Grading {
    var result = GradeResult(verdict: .correct, feedback: "Looks right.")
    func grade(problem: GradingContent, solution: GradingContent,
               attempt: GradingContent) async throws -> GradeResult {
        try await Task.sleep(for: .milliseconds(600))
        return result
    }
}

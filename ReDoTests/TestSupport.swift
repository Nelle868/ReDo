import SwiftData
import Foundation
@testable import ReDo

@MainActor
enum TestSupport {
    static func makeContext() throws -> ModelContext {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: Problem.self, Attempt.self, configurations: config)
        return ModelContext(container)
    }

    static func makeProblem(in context: ModelContext) -> Problem {
        let problem = Problem(problemImage: Data([1]), solutionImage: Data([2]),
                              course: "CS 189", topic: "SVMs", missReason: "Sign error")
        context.insert(problem)
        return problem
    }
}

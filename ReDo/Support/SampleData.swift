#if DEBUG
import SwiftUI
import SwiftData

/// Debug-only test profile: its own on-device store, seeded with the example
/// problems from the Figma prototype. Never syncs; never mixes with an account.
enum TestProfile {
    static let container: ModelContainer = {
        let url = URL.applicationSupportDirectory.appending(path: "TestProfile.store")
        do {
            let container = try ModelContainer(for: Problem.self, Attempt.self,
                                               configurations: ModelConfiguration("TestProfile", url: url))
            SampleData.seedIfEmpty(container.mainContext)
            return container
        } catch {
            fatalError("Couldn't open the test profile store: \(error)")
        }
    }()

    /// Clears the test profile and reloads the examples.
    static func reset() {
        let context = container.mainContext
        for problem in (try? context.fetch(FetchDescriptor<Problem>())) ?? [] { context.delete(problem) }
        try? context.save()
        SampleData.seedIfEmpty(context)
    }
}

/// Example problems used by the test profile (same examples as the Figma prototype).
enum SampleData {
    static func seedIfEmpty(_ context: ModelContext) {
        guard ((try? context.fetchCount(FetchDescriptor<Problem>())) ?? 0) == 0 else { return }
        let samples: [(String, String, String, String, Int, [Verdict])] = [
            ("CS 189", "Logistic regression", "∇ℓ(w) = Xᵀ(σ(Xw) − y)", "Derive the gradient of the negative log-likelihood.", 0, [.incorrect, .correct]),
            ("MATH 54", "Eigenvalues", "det(A − λI) = 0", "Find the eigenvalues and a basis for each eigenspace.", 0, [.correct]),
            ("PHYS 7B", "Electric potential", "V(r) = − ∫ E · dℓ", "Find the potential at point P relative to infinity.", 0, [.incorrect, .partial, .incorrect]),
            ("CS 189", "Kernel methods", "K(x, z) = φ(x)ᵀφ(z)", "Show that this function is a valid kernel.", 1, [.correct, .correct, .correct, .partial]),
            ("MATH 54", "Orthogonality", "projᵥ u = (u · v / v · v)v", "Find the closest point in the subspace.", 5, [.partial, .correct]),
        ]
        let calendar = Calendar.current
        for (offset, sample) in samples.enumerated() {
            let (course, topic, equation, detail, dueIn, verdicts) = sample
            let problem = Problem(problemImage: render(course: course, equation: equation, detail: detail),
                                  solutionImage: render(course: course, equation: equation, detail: "Solution: apply the definition, simplify, check the sign."),
                                  course: course, topic: topic, missReason: offset == 0 ? "Dropped a transpose" : "")
            context.insert(problem)
            for (i, verdict) in verdicts.enumerated() {
                let date = calendar.date(byAdding: .day, value: -(verdicts.count - i) - offset, to: .now)!
                let attempt = Attempt(image: problem.problemImage, verdict: verdict, feedback: LocalStore.sampleFeedbackMarker, date: date)
                attempt.problem = problem
                context.insert(attempt)
                problem.record(verdict)
            }
            problem.nextDue = calendar.date(byAdding: .day, value: dueIn, to: .now.addingTimeInterval(-60))!
        }
        seedCodingExample(context)
        try? context.save()
    }

    /// A text-only coding problem (LeetCode style), written for this app.
    private static func seedCodingExample(_ context: ModelContext) {
        let problem = Problem(
            problemImage: Data(), solutionImage: Data(),
            course: "LeetCode", topic: "Hash maps",
            missReason: "Used nested loops — O(n²) timed out",
            problemText: """
            Given an array of integers nums and an integer target, return the indices of the \
            two different elements that add up to target. Exactly one valid pair exists.

            Example: nums = [3, 8, 11, 5], target = 13 → [1, 3]
            """,
            solutionText: """
            def pair_sum(nums, target):
                seen = {}                      # value -> index
                for i, x in enumerate(nums):
                    if target - x in seen:
                        return [seen[target - x], i]
                    seen[x] = i
            # O(n) time, O(n) space
            """,
            link: "leetcode.com/problemset")
        context.insert(problem)
        let attempt = Attempt(image: Data(), verdict: .partial, feedback: LocalStore.sampleFeedbackMarker,
                              date: Calendar.current.date(byAdding: .day, value: -2, to: .now)!)
        attempt.problem = problem
        context.insert(attempt)
        problem.record(.partial)
        problem.nextDue = .now.addingTimeInterval(-60)
    }

    private static func render(course: String, equation: String, detail: String) -> Data {
        let view = VStack(alignment: .leading, spacing: 28) {
            Text("\(course) · PRACTICE").font(.system(size: 14, weight: .semibold, design: .monospaced))
                .foregroundStyle(Palette.paperLabel)
            Text(equation).font(.system(size: 34, weight: .semibold, design: .serif))
                .frame(maxWidth: .infinity)
            Text(detail).font(.system(size: 22, design: .serif))
            ForEach(0..<3, id: \.self) { _ in Rectangle().fill(Palette.paperLine).frame(height: 1) }
        }
        .foregroundStyle(Palette.paperInk)
        .padding(40)
        .frame(width: 600, height: 600, alignment: .topLeading)
        .background(Palette.paper)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        return renderer.uiImage?.jpegData(compressionQuality: 0.8) ?? Data()
    }
}
#endif

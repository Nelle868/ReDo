import Foundation
import SwiftData

extension Problem {
    /// Section 4.3: due = nextDue <= end of today (local time).
    func isDue(now: Date = .now, calendar: Calendar = .current) -> Bool {
        nextDue <= Self.endOfDay(now, calendar: calendar)
    }

    static func endOfDay(_ date: Date, calendar: Calendar = .current) -> Date {
        let start = calendar.startOfDay(for: date)
        return calendar.date(byAdding: DateComponents(day: 1, second: -1), to: start)!
    }

    /// Figma card meta: "Due today", "Tomorrow", or a short date.
    func dueLabel(now: Date = .now, calendar: Calendar = .current) -> String {
        if isDue(now: now, calendar: calendar) { return "Due today" }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now)!
        if calendar.isDate(nextDue, inSameDayAs: tomorrow) { return "Tomorrow" }
        return nextDue.formatted(.dateTime.month(.abbreviated).day())
    }

    var displayTopic: String {
        let trimmed = topic.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled problem" : trimmed
    }

    var displayCourse: String {
        course.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Figma card subtitle: "2 redos completed".
    var redoCountLabel: String {
        "\(redoCount) \(redoCount == 1 ? "redo" : "redos") completed"
    }

    /// Stable key for image caches.
    var cacheKey: String { "\(persistentModelID.hashValue)" }

    var hasProblemImage: Bool { !problemImage.isEmpty }
    var hasSolutionImage: Bool { !solutionImage.isEmpty }
    var trimmedProblemText: String { problemText.trimmingCharacters(in: .whitespacesAndNewlines) }
    var trimmedSolutionText: String { solutionText.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The link as a URL, adding https:// when it was typed without a scheme.
    var linkURL: URL? {
        let trimmed = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let withScheme = trimmed.contains("://") ? trimmed : "https://" + trimmed
        guard let url = URL(string: withScheme), url.scheme == "https" || url.scheme == "http",
              url.host() != nil else { return nil }
        return url
    }

    /// A problem needs a problem (photo or text) and a solution (photo or text).
    static func isComplete(problemImage: Data?, problemText: String,
                           solutionImage: Data?, solutionText: String) -> Bool {
        let hasProblem = !(problemImage?.isEmpty ?? true)
            || !problemText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasSolution = !(solutionImage?.isEmpty ?? true)
            || !solutionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return hasProblem && hasSolution
    }

    /// Valid (non-invalid) graded attempts.
    var gradedAttempts: [Attempt] { attempts.filter { $0.verdict != .invalid } }
}

extension Verdict {
    /// Score used for accuracy stats: correct 1, partial ½, incorrect 0.
    var score: Double? {
        switch self {
        case .correct: return 1
        case .partial: return 0.5
        case .incorrect: return 0
        case .invalid: return nil
        }
    }
}

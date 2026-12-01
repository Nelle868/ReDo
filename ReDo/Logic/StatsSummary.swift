import Foundation
import SwiftData

/// Numbers behind the Figma Stats screen.
enum StatsSummary {
    struct CourseAccuracy: Identifiable, Equatable {
        let course: String
        let percent: Int
        var id: String { course }
    }

    struct WeakTopic: Identifiable, Equatable {
        let topic: String
        let course: String
        let percent: Int
        var id: String { course + "|" + topic }
    }

    /// Longest run of consecutive streak days ever.
    static func bestStreak(from attempts: [Attempt], calendar: Calendar = .current) -> Int {
        let days = Set(attempts.filter(\.countsForStreak).map { calendar.startOfDay(for: $0.date) }).sorted()
        var best = 0, run = 0
        var previous: Date?
        for day in days {
            if let previous, calendar.dateComponents([.day], from: previous, to: day).day == 1 {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            previous = day
        }
        return best
    }

    /// Accuracy per class over the last `days` days (correct 1, partial ½, incorrect 0).
    static func accuracyByCourse(_ attempts: [Attempt], days: Int = 30,
                                 now: Date = .now, calendar: Calendar = .current) -> [CourseAccuracy] {
        let cutoff = calendar.date(byAdding: .day, value: -days, to: calendar.startOfDay(for: now))!
        var scores: [String: [Double]] = [:]
        for attempt in attempts where attempt.date >= cutoff {
            guard let score = attempt.verdict.score, let problem = attempt.problem else { continue }
            let course = problem.displayCourse.isEmpty ? "Other" : problem.displayCourse
            scores[course, default: []].append(score)
        }
        return scores.map { CourseAccuracy(course: $0.key, percent: percent($0.value)) }
            .sorted { $0.percent == $1.percent ? $0.course < $1.course : $0.percent > $1.percent }
    }

    /// Lowest-accuracy topics, all time.
    static func weakestTopics(_ problems: [Problem], limit: Int = 3) -> [WeakTopic] {
        var scores: [String: (topic: String, course: String, values: [Double])] = [:]
        for problem in problems {
            let values = problem.attempts.compactMap(\.verdict.score)
            guard !values.isEmpty else { continue }
            let key = problem.displayCourse + "|" + problem.displayTopic.lowercased()
            scores[key, default: (problem.displayTopic, problem.displayCourse, [])].values += values
        }
        return scores.values
            .map { WeakTopic(topic: $0.topic, course: $0.course, percent: percent($0.values)) }
            .sorted { $0.percent == $1.percent ? $0.topic < $1.topic : $0.percent < $1.percent }
            .prefix(limit).map { $0 }
    }

    /// Heatmap levels (0–3) for the last `days` days, oldest first.
    static func history(_ attempts: [Attempt], days: Int = 49,
                        now: Date = .now, calendar: Calendar = .current) -> [Int] {
        var counts: [Date: Int] = [:]
        for attempt in attempts where attempt.verdict != .invalid {
            counts[calendar.startOfDay(for: attempt.date), default: 0] += 1
        }
        let today = calendar.startOfDay(for: now)
        return (0..<days).map { index in
            let day = calendar.date(byAdding: .day, value: index - (days - 1), to: today)!
            return min(3, counts[day] ?? 0)
        }
    }

    private static func percent(_ values: [Double]) -> Int {
        Int((values.reduce(0, +) / Double(values.count) * 100).rounded())
    }
}

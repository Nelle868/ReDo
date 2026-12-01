import SwiftData
import Foundation

enum Verdict: String, Codable {
    case correct, partial, incorrect, invalid
}

enum Mastery: String, Codable, CaseIterable {
    case needsWork, intermediate, master

    var label: String {
        switch self {
        case .needsWork:    return "Needs Work"
        case .intermediate: return "Intermediate"
        case .master:       return "Master"
        }
    }
}

@Model
class Problem {
    // Each side is a photo, text (pasted statement / code), or both.
    // An empty `Data` means "no photo" (keeps old stores migrating cleanly).
    @Attribute(.externalStorage) var problemImage: Data
    @Attribute(.externalStorage) var solutionImage: Data
    var problemText: String = ""
    var solutionText: String = ""
    var link: String = ""           // e.g. the LeetCode URL
    var course: String              // shown as "Category" (CS 189, LeetCode, …)
    var topic: String
    var missReason: String
    var dateAdded: Date

    // Scheduling
    var nextDue: Date
    var intervalDays: Int
    var redoCount: Int

    // Mastery
    var masteryRaw: String = Mastery.needsWork.rawValue
    var hasRedFlag: Bool = false
    var correctsTowardNext: Int = 0

    // Cloud sync (Supabase). Defaults keep old local stores migrating cleanly.
    var remoteID: UUID = UUID()
    var updatedAt: Date = Date.now
    var needsUpload: Bool = true
    var imagesUploaded: Bool = false

    @Relationship(deleteRule: .cascade, inverse: \Attempt.problem)
    var attempts: [Attempt] = []

    var mastery: Mastery {
        get { Mastery(rawValue: masteryRaw) ?? .needsWork }
        set { masteryRaw = newValue.rawValue }
    }
    var hasGreenFlag: Bool { mastery == .master }
    var showsProgress: Bool { mastery != .master && !hasRedFlag }

    init(problemImage: Data, solutionImage: Data,
         course: String, topic: String, missReason: String,
         problemText: String = "", solutionText: String = "", link: String = "") {
        self.problemImage = problemImage
        self.solutionImage = solutionImage
        self.problemText = problemText
        self.solutionText = solutionText
        self.link = link
        self.course = course
        self.topic = topic
        self.missReason = missReason
        self.dateAdded = .now
        self.nextDue = Calendar.current.date(byAdding: .day, value: 1, to: .now)!
        self.intervalDays = 1
        self.redoCount = 0
    }

    // Call after every graded attempt
    func record(_ verdict: Verdict) {
        applyMastery(verdict)
        schedule(after: verdict)
        updatedAt = .now
        needsUpload = true
    }

    // MARK: - Mastery

    private func applyMastery(_ verdict: Verdict) {
        switch verdict {
        case .correct:   handleCorrect()
        case .incorrect: handleIncorrect()
        case .partial, .invalid: return
        }
    }

    private func handleCorrect() {
        switch mastery {
        case .needsWork:
            if hasRedFlag {
                hasRedFlag = false          // removes flag; doesn't count toward promotion
                correctsTowardNext = 0
                return
            }
            correctsTowardNext += 1
            if correctsTowardNext >= 2 { setLevel(.intermediate) }

        case .intermediate:
            correctsTowardNext += 1
            if correctsTowardNext >= 2 { setLevel(.master) }

        case .master:
            break
        }
    }

    private func handleIncorrect() {
        switch mastery {
        case .needsWork:
            hasRedFlag = true
            correctsTowardNext = 0
        case .intermediate:
            setLevel(.needsWork)            // demotion alone doesn't add a red flag
        case .master:
            setLevel(.intermediate)
        }
    }

    private func setLevel(_ level: Mastery) {
        mastery = level
        correctsTowardNext = 0
    }

    // MARK: - Scheduling

    private func schedule(after verdict: Verdict) {
        switch verdict {
        case .correct:   intervalDays = max(3, intervalDays * 2)
        case .partial:   intervalDays = max(1, intervalDays)
        case .incorrect: intervalDays = 1
        case .invalid:   return
        }
        redoCount += 1
        nextDue = Calendar.current.date(byAdding: .day, value: intervalDays, to: .now)!
    }
}

@Model
class Attempt {
    @Attribute(.externalStorage) var image: Data
    var date: Date
    var verdictRaw: String
    var feedback: String
    var problem: Problem?

    // Cloud sync: the verdict syncs. `image` is empty: redo photos are
    // deleted after grading (see RedoSession.submit).
    var remoteID: UUID = UUID()
    var needsUpload: Bool = true

    var verdict: Verdict { Verdict(rawValue: verdictRaw) ?? .invalid }
    var countsForStreak: Bool { verdict == .correct || verdict == .partial }

    init(image: Data, verdict: Verdict, feedback: String, date: Date = .now) {
        self.image = image
        self.date = date
        self.verdictRaw = verdict.rawValue
        self.feedback = feedback
    }
}

import SwiftData
import Foundation

/// The grader's judgment of one redo attempt.
///
/// The raw values match the strings the grader returns and the values stored
/// in ``Attempt``.
enum Verdict: String, Codable {
    /// The right result by sound reasoning.
    case correct
    /// The right approach with a small slip or a missing piece.
    case partial
    /// The wrong approach or the wrong result.
    case incorrect
    /// Blank, unreadable, for a different problem, or a copy of the solution.
    /// It doesn't change mastery or the schedule, and the solution stays hidden.
    case invalid
}

/// A problem's mastery rank, from lowest to highest.
///
/// See ``Problem/record(_:)`` for how verdicts move a problem between ranks.
enum Mastery: String, Codable, CaseIterable {
    /// The lowest rank, and where every problem starts.
    case needsWork
    /// The middle rank.
    case intermediate
    /// The highest rank. Shown with a green flag.
    case master

    /// The rank's display name: "Needs Work", "Intermediate" or "Master".
    var label: String {
        switch self {
        case .needsWork:    return "Needs Work"
        case .intermediate: return "Intermediate"
        case .master:       return "Master"
        }
    }
}

/// A problem the user got wrong, saved with its solution to redo on a schedule.
///
/// The problem and the solution are each a photo, text, or both. Every redo
/// adds an ``Attempt``, and ``record(_:)`` updates the mastery rank and the
/// schedule from its verdict.
@Model
class Problem {
    // Each side is a photo, text (pasted statement / code), or both.
    // An empty `Data` means "no photo" (keeps old stores migrating cleanly).
    /// The problem photo, as encoded image data. Empty means no photo.
    @Attribute(.externalStorage) var problemImage: Data
    /// The solution photo, as encoded image data. Empty means no photo.
    @Attribute(.externalStorage) var solutionImage: Data
    /// The problem as text, such as a pasted statement. Empty means none.
    var problemText: String = ""
    /// The solution as text, such as code. Empty means none.
    var solutionText: String = ""
    /// An optional link for the problem, such as a LeetCode URL. Empty means none.
    var link: String = ""           // e.g. the LeetCode URL
    /// The problem's category, such as "CS 189" or "LeetCode". Shown as "Category".
    var course: String              // shown as "Category" (CS 189, LeetCode, …)
    /// The topic the problem covers.
    var topic: String
    /// A one-line note on why the user missed it.
    var missReason: String
    /// When the problem was added.
    var dateAdded: Date

    // Scheduling
    /// When the problem is next due. A new problem is due one day after it's added.
    var nextDue: Date
    /// The current gap between redos, in days. Starts at 1.
    var intervalDays: Int
    /// The number of graded redos, not counting invalid ones.
    var redoCount: Int

    // Mastery
    /// The stored raw value of ``mastery``.
    var masteryRaw: String = Mastery.needsWork.rawValue
    /// Whether the problem has a red flag, added by an incorrect redo at ``Mastery/needsWork``.
    var hasRedFlag: Bool = false
    /// Correct redos at the current rank toward the next one, 0 to 1. Two promote.
    var correctsTowardNext: Int = 0

    // Cloud sync (Supabase). Defaults keep old local stores migrating cleanly.
    /// The problem's ID in the cloud database.
    var remoteID: UUID = UUID()
    /// When the problem last changed, for sync.
    var updatedAt: Date = Date.now
    /// Whether the problem has local changes that haven't been uploaded.
    var needsUpload: Bool = true
    /// Whether the problem and solution photos have been uploaded.
    var imagesUploaded: Bool = false

    /// Every redo of this problem. Deleting the problem deletes them.
    @Relationship(deleteRule: .cascade, inverse: \Attempt.problem)
    var attempts: [Attempt] = []

    /// The mastery rank. An unrecognized stored value reads as ``Mastery/needsWork``.
    var mastery: Mastery {
        get { Mastery(rawValue: masteryRaw) ?? .needsWork }
        set { masteryRaw = newValue.rawValue }
    }
    /// Whether to show a green flag: `true` at ``Mastery/master``.
    var hasGreenFlag: Bool { mastery == .master }
    /// Whether to show progress toward the next rank (`n/2`). Hidden at
    /// ``Mastery/master`` and while red-flagged.
    var showsProgress: Bool { mastery != .master && !hasRedFlag }

    /// Creates a problem at ``Mastery/needsWork`` with no flags, due in one day.
    ///
    /// - Parameters:
    ///   - problemImage: The problem photo, or empty data for none.
    ///   - solutionImage: The solution photo, or empty data for none.
    ///   - course: The category, such as "CS 189".
    ///   - topic: The topic.
    ///   - missReason: Why the user missed it.
    ///   - problemText: The problem as text. Defaults to none.
    ///   - solutionText: The solution as text. Defaults to none.
    ///   - link: A link for the problem. Defaults to none.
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

    /// Updates the mastery rank and the schedule after a graded redo.
    ///
    /// Mastery:
    /// - ``Verdict/correct``: at ``Mastery/needsWork`` with a red flag, removes
    ///   the flag without counting toward promotion. Otherwise adds 1 to
    ///   ``correctsTowardNext``, and at 2 moves up one rank and resets it to 0.
    ///   At ``Mastery/master`` nothing changes.
    /// - ``Verdict/incorrect``: at ``Mastery/needsWork``, adds a red flag.
    ///   Otherwise moves down one rank without a flag. Either way
    ///   ``correctsTowardNext`` resets to 0.
    /// - ``Verdict/partial`` and ``Verdict/invalid``: no change.
    ///
    /// Schedule, for every verdict except ``Verdict/invalid``:
    /// ``intervalDays`` becomes `max(3, intervalDays * 2)` for correct,
    /// stays the same (at least 1) for partial, and becomes 1 for incorrect.
    /// Then ``redoCount`` goes up by 1 and ``nextDue`` is set to `intervalDays`
    /// days from now.
    ///
    /// Every verdict, including invalid, sets ``updatedAt`` to now and marks
    /// the problem for upload.
    ///
    /// - Parameter verdict: The verdict of the redo.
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

/// One graded redo of a problem.
///
/// Only the verdict, the feedback and the date are kept. ``RedoSession`` saves
/// attempts with an empty ``image``.
@Model
class Attempt {
    /// A photo of the attempt. ``RedoSession`` always stores empty data here.
    @Attribute(.externalStorage) var image: Data
    /// When the attempt was graded.
    var date: Date
    /// The stored raw value of ``verdict``.
    var verdictRaw: String
    /// The grader's feedback.
    var feedback: String
    /// The problem this attempt belongs to.
    var problem: Problem?

    // Cloud sync: the verdict syncs. `image` is empty: redo photos are
    // deleted after grading (see RedoSession.submit).
    /// The attempt's ID in the cloud database.
    var remoteID: UUID = UUID()
    /// Whether the attempt hasn't been uploaded yet.
    var needsUpload: Bool = true

    /// The verdict. An unrecognized stored value reads as ``Verdict/invalid``.
    var verdict: Verdict { Verdict(rawValue: verdictRaw) ?? .invalid }
    /// Whether this attempt counts toward the streak: `true` for
    /// ``Verdict/correct`` and ``Verdict/partial``.
    var countsForStreak: Bool { verdict == .correct || verdict == .partial }

    /// Creates an attempt.
    ///
    /// - Parameters:
    ///   - image: A photo of the attempt, or empty data for none.
    ///   - verdict: The grader's verdict.
    ///   - feedback: The grader's feedback.
    ///   - date: When it was graded. Defaults to now.
    init(image: Data, verdict: Verdict, feedback: String, date: Date = .now) {
        self.image = image
        self.date = date
        self.verdictRaw = verdict.rawValue
        self.feedback = feedback
    }
}

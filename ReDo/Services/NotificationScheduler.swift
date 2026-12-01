import Foundation
import SwiftData
import UserNotifications

/// Daily reminder (section 4.7, amended): asks for the redos still needed to
/// hit the 2-per-day goal. Computed at scheduling time, so this is rescheduled
/// on launch, foreground, after saving a problem, and after every grade.
enum NotificationScheduler {
    static let reminderMinutesKey = "reminderMinutes"
    static let defaultReminderMinutes = 9 * 60
    private static let idPrefix = "daily-reminder-"
    private static let daysAhead = 7

    static var reminderMinutes: Int {
        UserDefaults.standard.object(forKey: reminderMinutesKey) as? Int ?? defaultReminderMinutes
    }

    /// Called right after a problem is saved (never on first launch).
    static func requestPermissionIfNeeded() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .notDetermined else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    static func reschedule(context: ModelContext) {
        let hasProblems = ((try? context.fetchCount(FetchDescriptor<Problem>())) ?? 0) > 0
        let attempts = (try? context.fetch(FetchDescriptor<Attempt>())) ?? []
        let doneToday = DailyGoal.doneToday(attempts)
        Task { await reschedule(hasProblems: hasProblems, doneToday: doneToday) }
    }

    /// How many redos the reminder asks for (user rule, 2026-11-30):
    /// 0 done today → 2, 1 done → 1, 2 or more → no reminder.
    static func reminderCount(doneToday: Int) -> Int {
        max(0, DailyGoal.target - doneToday)
    }

    static func message(count: Int) -> String {
        "\(count) \(count == 1 ? "problem" : "problems") to redo today"
    }

    /// Schedules the next week of reminders. Today's uses today's progress;
    /// later days start at 0 done. Re-run after every grade so today's stays
    /// accurate. Nothing is scheduled before the first problem exists.
    static func reschedule(hasProblems: Bool, doneToday: Int, now: Date = .now,
                           calendar: Calendar = .current) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(
            withIdentifiers: (0..<daysAhead).map { idPrefix + String($0) })
        guard hasProblems else { return }

        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }

        let minutes = reminderMinutes
        for offset in 0..<daysAhead {
            let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now))!
            guard let fire = calendar.date(bySettingHour: minutes / 60, minute: minutes % 60,
                                           second: 0, of: day), fire > now else { continue }
            let count = reminderCount(doneToday: offset == 0 ? doneToday : 0)
            guard count > 0 else { continue }

            let content = UNMutableNotificationContent()
            content.title = "ReDo"
            content.body = message(count: count)
            content.sound = .default
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: idPrefix + String(offset),
                                                        content: content, trigger: trigger))
        }
    }
}

import SwiftUI
import SwiftData

/// Reminder time + appearance. Not in Figma; uses Figma tokens (approved).
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @AppStorage(NotificationScheduler.reminderMinutesKey)
    private var reminderMinutes = NotificationScheduler.defaultReminderMinutes
    @AppStorage(AppearanceMode.storageKey) private var appearance: AppearanceMode = .system

    private var reminderTime: Binding<Date> {
        Binding {
            Calendar.current.date(bySettingHour: reminderMinutes / 60, minute: reminderMinutes % 60,
                                  second: 0, of: .now) ?? .now
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            reminderMinutes = (parts.hour ?? 9) * 60 + (parts.minute ?? 0)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                AccountSection()

                Section {
                    DatePicker("Reminder time", selection: reminderTime, displayedComponents: .hourAndMinute)
                } header: {
                    Text("Daily reminder")
                } footer: {
                    Text("A daily nudge toward your 2 redos: “2 problems to redo today”, or “1” if you’ve done one. No reminder once you’ve done 2.")
                }
                .listRowBackground(Palette.surface)

                Section("Appearance") {
                    Picker("Appearance", selection: $appearance) {
                        Text("System").tag(AppearanceMode.system)
                        Text("Light").tag(AppearanceMode.light)
                        Text("Dark").tag(AppearanceMode.dark)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                .listRowBackground(Palette.surface)

                Section {
                    Text("Redos are graded by Google Gemini. On the free tier, Google may use the photos you submit to improve its products.")
                        .textStyle(.caption)
                        .foregroundStyle(Palette.secondary)
                } header: {
                    Text("AI grading")
                }
                .listRowBackground(Palette.surface)
            }
            .scrollContentBackground(.hidden)
            .background(Palette.background)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.fontWeight(.semibold)
                }
            }
        }
        .tint(Palette.accent)
        .onChange(of: reminderMinutes) { _, _ in NotificationScheduler.reschedule(context: context) }
    }
}

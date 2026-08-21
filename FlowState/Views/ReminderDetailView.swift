import SwiftData
import SwiftUI

struct ReminderDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.appEnvironment) private var appEnvironment

    private let reminder: Reminder?
    private let preset: PresetReminder?

    @State private var title: String
    @State private var message: String
    @State private var selectedIcon: String
    @State private var intervalMinutes: Int
    @State private var activeStartTime: Date
    @State private var activeEndTime: Date
    @State private var activeDays: Set<Int>
    @State private var isEnabled: Bool

    init(reminder: Reminder? = nil, preset: PresetReminder? = nil) {
        self.reminder = reminder
        self.preset = preset

        let defaults = reminder ?? preset?.makeReminder()
        _title = State(initialValue: defaults?.title ?? "")
        _message = State(initialValue: defaults?.message ?? "")
        _selectedIcon = State(initialValue: defaults?.icon ?? "bell.fill")
        _intervalMinutes = State(initialValue: defaults?.intervalMinutes ?? 60)
        _activeStartTime = State(initialValue: defaults?.activeStartTime ?? DateHelpers.time(hour: 9, minute: 0))
        _activeEndTime = State(initialValue: defaults?.activeEndTime ?? DateHelpers.time(hour: 17, minute: 0))
        _activeDays = State(initialValue: Set(defaults?.activeDays ?? [1, 2, 3, 4, 5]))
        _isEnabled = State(initialValue: defaults?.isEnabled ?? true)
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !activeDays.isEmpty
    }

    private var intervalLabel: String {
        if intervalMinutes == 1 {
            return "Every 1 minute"
        }
        return "Every \(intervalMinutes) minutes"
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("Reminder") {
                    TextField("Title", text: $title)

                    TextField("Message (optional)", text: $message, axis: .vertical)
                        .lineLimit(2...4)

                    Toggle("Enabled", isOn: $isEnabled)
                }

                Section("Icon") {
                    IconPickerView(selectedIcon: $selectedIcon)
                }

                Section("Schedule") {
                    Stepper(value: $intervalMinutes, in: 1...480, step: 1) {
                        Text(intervalLabel)
                    }

                    DatePicker("Active from", selection: $activeStartTime, displayedComponents: .hourAndMinute)
                    DatePicker("Active until", selection: $activeEndTime, displayedComponents: .hourAndMinute)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Active days")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        HStack(spacing: 6) {
                            ForEach(DateHelpers.weekdayLabels, id: \.index) { day in
                                DayToggleButton(
                                    label: day.short,
                                    isSelected: activeDays.contains(day.index)
                                ) {
                                    toggleDay(day.index)
                                }
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)

                Spacer()

                Button("Save") { save() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSave)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.bar)
        }
        .navigationTitle(reminder == nil ? "New Reminder" : "Edit Reminder")
    }

    private func toggleDay(_ day: Int) {
        if activeDays.contains(day) {
            activeDays.remove(day)
        } else {
            activeDays.insert(day)
        }
    }

    private func save() {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }

        let sortedDays = activeDays.sorted()
        guard !sortedDays.isEmpty else { return }

        if let reminder {
            reminder.title = trimmedTitle
            reminder.message = message.isEmpty ? nil : message
            reminder.icon = selectedIcon
            reminder.intervalMinutes = intervalMinutes
            reminder.activeStartTime = activeStartTime
            reminder.activeEndTime = activeEndTime
            reminder.activeDays = sortedDays
            reminder.isEnabled = isEnabled
            try? modelContext.save()
            appEnvironment?.schedulerService.refreshReminder(id: reminder.id)
        } else {
            let newReminder = Reminder(
                title: trimmedTitle,
                message: message.isEmpty ? nil : message,
                icon: selectedIcon,
                intervalMinutes: intervalMinutes,
                activeStartTime: activeStartTime,
                activeEndTime: activeEndTime,
                activeDays: sortedDays,
                isEnabled: isEnabled
            )
            modelContext.insert(newReminder)
            try? modelContext.save()
            appEnvironment?.schedulerService.refreshReminder(id: newReminder.id)
        }

        dismiss()
    }
}

private struct DayToggleButton: View {
    let label: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.caption.weight(.semibold))
                .frame(width: 28, height: 28)
                .background(isSelected ? Color.accentColor : Color.secondary.opacity(0.15), in: Circle())
                .foregroundStyle(isSelected ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    NavigationStack {
        ReminderDetailView(
            preset: PresetReminders.all.first
        )
    }
    .modelContainer(for: [Reminder.self, AppSettings.self], inMemory: true)
}

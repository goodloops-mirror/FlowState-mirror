import SwiftData
import SwiftUI

struct ReminderDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.appEnvironment) private var appEnvironment

    private let reminder: Reminder?
    private let preset: PresetReminder?
    private let onCancel: () -> Void
    private let onSave: () -> Void

    @State private var title: String
    @State private var message: String
    @State private var selectedIcon: String
    @State private var intervalMinutes: Int
    @State private var activeStartTime: Date
    @State private var activeEndTime: Date
    @State private var activeDays: Set<Int>
    @State private var isEnabled: Bool
    @State private var playSound: Bool

    init(
        reminder: Reminder? = nil,
        preset: PresetReminder? = nil,
        onCancel: @escaping () -> Void = {},
        onSave: @escaping () -> Void = {}
    ) {
        self.reminder = reminder
        self.preset = preset
        self.onCancel = onCancel
        self.onSave = onSave

        let defaults = reminder ?? preset?.makeReminder()
        _title = State(initialValue: defaults?.title ?? "")
        _message = State(initialValue: defaults?.message ?? "")
        _selectedIcon = State(initialValue: defaults?.icon ?? "bell.fill")
        _intervalMinutes = State(initialValue: defaults?.intervalMinutes ?? 60)
        _activeStartTime = State(initialValue: defaults?.activeStartTime ?? DateHelpers.time(hour: 9, minute: 0))
        _activeEndTime = State(initialValue: defaults?.activeEndTime ?? DateHelpers.time(hour: 17, minute: 0))
        _activeDays = State(initialValue: Set(defaults?.activeDays ?? [1, 2, 3, 4, 5, 6, 7]))
        _isEnabled = State(initialValue: defaults?.isEnabled ?? true)
        _playSound = State(initialValue: defaults?.playSound ?? false)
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

    private var screenTitle: String {
        reminder == nil ? "New Reminder" : "Edit Reminder"
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Cancel") { onCancel() }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.borderless)

                Spacer()

                Text(screenTitle)
                    .font(.headline)

                Spacer()

                Button("Save") { save() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderless)
                    .fontWeight(.semibold)
                    .disabled(!canSave)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            Divider()

            Form {
                Section("Reminder") {
                    TextField("Title", text: $title)

                    TextField("Message (optional)", text: $message, axis: .vertical)
                        .lineLimit(2...4)

                    Toggle("Enabled", isOn: $isEnabled)
                    Toggle("Play sound", isOn: $playSound)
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
        }
        .toolbar(.hidden)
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
            reminder.playSound = playSound
            print("[UI SAVE EDIT] save() — \"\(trimmedTitle)\" interval=\(intervalMinutes)m enabled=\(isEnabled)")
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
                isEnabled: isEnabled,
                playSound: playSound
            )
            print("[UI SAVE NEW] save() — \"\(trimmedTitle)\" interval=\(intervalMinutes)m enabled=\(isEnabled)")
            modelContext.insert(newReminder)
            try? modelContext.save()
            appEnvironment?.schedulerService.refreshReminder(id: newReminder.id)
        }

        onSave()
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

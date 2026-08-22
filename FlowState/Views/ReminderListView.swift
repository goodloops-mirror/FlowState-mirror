import AppKit
import SwiftData
import SwiftUI

struct ReminderListView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.appEnvironment) private var appEnvironment

    @Query(sort: \Reminder.createdAt) private var reminders: [Reminder]

    @State private var navigationPath = NavigationPath()

    var body: some View {
        VStack(spacing: 0) {
            NavigationStack(path: $navigationPath) {
                VStack(spacing: 0) {
                    headerBar

                    Divider()

                    Group {
                        if reminders.isEmpty {
                            emptyState
                        } else {
                            reminderList
                        }
                    }
                }
                .toolbar(.hidden)
                .navigationDestination(for: FlowStateRoute.self) { route in
                    switch route {
                    case .new:
                        ReminderDetailView(
                            onCancel: { navigationPath.removeLast() },
                            onSave: { navigationPath = NavigationPath() }
                        )
                    case .edit(let reminderID):
                        if let reminder = reminders.first(where: { $0.id == reminderID }) {
                            ReminderDetailView(
                                reminder: reminder,
                                onCancel: { navigationPath.removeLast() },
                                onSave: { navigationPath = NavigationPath() }
                            )
                        } else {
                            ContentUnavailableView("Reminder not found", systemImage: "exclamationmark.triangle")
                        }
                    case .settings:
                        SettingsView {
                            navigationPath.removeLast()
                        }
                    case .presets:
                        PresetPickerView(
                            onClose: { navigationPath.removeLast() },
                            onSelect: { preset in
                                navigationPath.append(FlowStateRoute.preset(preset.id))
                            }
                        )
                    case .preset(let presetID):
                        if let preset = PresetReminders.all.first(where: { $0.id == presetID }) {
                            ReminderDetailView(
                                preset: preset,
                                onCancel: { navigationPath.removeLast() },
                                onSave: { navigationPath = NavigationPath() }
                            )
                        } else {
                            ContentUnavailableView("Preset not found", systemImage: "exclamationmark.triangle")
                        }
                    }
                }
            }

            Divider()

            HStack {
                Spacer()
                Button("Quit FlowState") {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
        }
        .frame(minWidth: 400, idealWidth: 420, minHeight: 520, idealHeight: 580)
    }

    private var headerBar: some View {
        HStack {
            Text("FlowState")
                .font(.headline)

            Spacer()

            HStack(spacing: 18) {
                Button {
                    navigationPath.append(FlowStateRoute.presets)
                } label: {
                    Image(systemName: "sparkles")
                }
                .buttonStyle(.borderless)
                .help("Add from preset")

                Button {
                    navigationPath.append(FlowStateRoute.settings)
                } label: {
                    Image(systemName: "gearshape")
                }
                .buttonStyle(.borderless)
                .help("Settings")

                Button {
                    navigationPath.append(FlowStateRoute.new)
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderless)
                .help("Add reminder")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var reminderList: some View {
        List {
            ForEach(reminders) { reminder in
                ReminderRowView(
                    reminder: reminder,
                    onToggle: { toggleReminder(reminder) },
                    onEdit: { navigationPath.append(FlowStateRoute.edit(reminder.id)) },
                    onFireNow: { fireNow(reminder) },
                    onDelete: { deleteReminder(reminder) }
                )
            }
            .onDelete(perform: deleteReminders)
        }
        .listStyle(.inset)
        .animation(.easeInOut(duration: 0.2), value: reminders.map(\.id))
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No Reminders Yet", systemImage: "bell.slash")
        } description: {
            Text("Add a reminder to get gentle nudges throughout your day.")
        } actions: {
            Button("Add Reminder") {
                navigationPath.append(FlowStateRoute.new)
            }
            .buttonStyle(.borderedProminent)

            Button("Browse Presets") {
                navigationPath.append(FlowStateRoute.presets)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func toggleReminder(_ reminder: Reminder) {
        reminder.isEnabled.toggle()
        print("[UI TOGGLE] toggleReminder() — \"\(reminder.title)\" enabled=\(reminder.isEnabled)")
        try? modelContext.save()
        appEnvironment?.schedulerService.refreshReminder(id: reminder.id)
    }

    private func fireNow(_ reminder: Reminder) {
        print("[UI FIRE NOW] fireNow() — \"\(reminder.title)\"")
        appEnvironment?.schedulerService.fireNow(reminderID: reminder.id)
    }

    private func deleteReminder(_ reminder: Reminder) {
        print("[UI DELETE] deleteReminder() — \"\(reminder.title)\"")
        modelContext.delete(reminder)
        try? modelContext.save()
        appEnvironment?.schedulerService.refreshAllReminders()
    }

    private func deleteReminders(at offsets: IndexSet) {
        for index in offsets {
            let reminder = reminders[index]
            print("[UI DELETE] deleteReminders() — \"\(reminder.title)\"")
            modelContext.delete(reminder)
        }
        try? modelContext.save()
        appEnvironment?.schedulerService.refreshAllReminders()
    }
}

private struct ReminderRowView: View {
    @Bindable var reminder: Reminder
    let onToggle: () -> Void
    let onEdit: () -> Void
    let onFireNow: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: reminder.icon)
                    .font(.title3)
                    .foregroundStyle(reminder.isEnabled ? .blue : .secondary)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text(reminder.title)
                        .font(.headline)
                        .foregroundStyle(reminder.isEnabled ? .primary : .secondary)

                    Text("\(reminder.intervalDescription) · \(reminder.activeWindowDescription)")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Text(reminder.activeDaysDescription)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }

                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onEdit)

            Button(action: onFireNow) {
                Image(systemName: "bell.badge")
            }
            .buttonStyle(.borderless)
            .help("Fire now")

            Toggle(isOn: Binding(
                get: { reminder.isEnabled },
                set: { _ in onToggle() }
            )) {
                EmptyView()
            }
            .toggleStyle(.switch)
            .labelsHidden()

            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .help("Delete reminder")

            Button(action: onEdit) {
                Image(systemName: "chevron.right")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Edit reminder")
        }
        .padding(.vertical, 4)
    }
}

private struct PresetPickerView: View {
    let onClose: () -> Void
    let onSelect: (PresetReminder) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    onClose()
                } label: {
                    Label("Back", systemImage: "chevron.left")
                }
                .buttonStyle(.borderless)

                Spacer()

                Text("Presets")
                    .font(.headline)

                Spacer()

                Label("Back", systemImage: "chevron.left")
                    .hidden()
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            Divider()

            List(PresetReminders.all) { preset in
                Button {
                    onSelect(preset)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: preset.icon)
                            .font(.title3)
                            .foregroundStyle(.blue)
                            .frame(width: 28)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(preset.title)
                                .font(.headline)
                            Text(preset.message)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                            Text("Every \(preset.intervalMinutes) minutes")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
            .listStyle(.inset)
        }
        .toolbar(.hidden)
    }
}

private enum FlowStateRoute: Hashable {
    case new
    case edit(UUID)
    case settings
    case presets
    case preset(UUID)
}

#Preview {
    ReminderListView()
        .modelContainer(for: [Reminder.self, AppSettings.self], inMemory: true)
}

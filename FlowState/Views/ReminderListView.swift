import AppKit
import SwiftData
import SwiftUI

struct ReminderListView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.appEnvironment) private var appEnvironment

    @Query(sort: \Reminder.createdAt) private var reminders: [Reminder]

    @State private var navigationPath = NavigationPath()
    @State private var showingPresets = false

    var body: some View {
        VStack(spacing: 0) {
        NavigationStack(path: $navigationPath) {
            Group {
                if reminders.isEmpty {
                    emptyState
                } else {
                    reminderList
                }
            }
            .navigationTitle("FlowState")
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        showingPresets = true
                    } label: {
                        Image(systemName: "sparkles")
                    }
                    .help("Add from preset")

                    Button {
                        navigationPath.append(FlowStateRoute.new)
                    } label: {
                        Image(systemName: "plus")
                    }
                    .help("Add reminder")
                }

                ToolbarItem(placement: .automatic) {
                    Button {
                        navigationPath.append(FlowStateRoute.settings)
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .help("Settings")
                }
            }
            .navigationDestination(for: FlowStateRoute.self) { route in
                switch route {
                case .new:
                    ReminderDetailView()
                case .edit(let reminderID):
                    if let reminder = reminders.first(where: { $0.id == reminderID }) {
                        ReminderDetailView(reminder: reminder)
                    } else {
                        ContentUnavailableView("Reminder not found", systemImage: "exclamationmark.triangle")
                    }
                case .settings:
                    SettingsView()
                case .preset(let presetID):
                    if let preset = PresetReminders.all.first(where: { $0.id == presetID }) {
                        ReminderDetailView(preset: preset)
                    } else {
                        ContentUnavailableView("Preset not found", systemImage: "exclamationmark.triangle")
                    }
                }
            }
            .sheet(isPresented: $showingPresets) {
                PresetPickerSheet { preset in
                    navigationPath.append(FlowStateRoute.preset(preset.id))
                    showingPresets = false
                }
            }
        }

            Divider()

            Button("Quit FlowState") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
            .padding(.vertical, 10)
        }
        .frame(minWidth: 400, idealWidth: 420, minHeight: 520, idealHeight: 580)
    }

    private var reminderList: some View {
        List {
            ForEach(reminders) { reminder in
                ReminderRowView(
                    reminder: reminder,
                    onToggle: { toggleReminder(reminder) },
                    onEdit: { navigationPath.append(FlowStateRoute.edit(reminder.id)) },
                    onFireNow: { fireNow(reminder) }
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
                showingPresets = true
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func toggleReminder(_ reminder: Reminder) {
        reminder.isEnabled.toggle()
        try? modelContext.save()
        appEnvironment?.schedulerService.refreshReminder(id: reminder.id)
    }

    private func fireNow(_ reminder: Reminder) {
        appEnvironment?.schedulerService.fireNow(reminderID: reminder.id)
    }

    private func deleteReminders(at offsets: IndexSet) {
        for index in offsets {
            let reminder = reminders[index]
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

    var body: some View {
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

            Spacer()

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

            Button(action: onEdit) {
                Image(systemName: "chevron.right")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture(perform: onEdit)
    }
}

private struct PresetPickerSheet: View {
    @Environment(\.dismiss) private var dismiss

    let onSelect: (PresetReminder) -> Void

    var body: some View {
        NavigationStack {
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
            .navigationTitle("Presets")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .frame(minWidth: 360, minHeight: 360)
    }
}

private enum FlowStateRoute: Hashable {
    case new
    case edit(UUID)
    case settings
    case preset(UUID)
}

#Preview {
    ReminderListView()
        .modelContainer(for: [Reminder.self, AppSettings.self], inMemory: true)
}

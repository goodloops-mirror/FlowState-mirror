import AppKit
import Foundation
import SwiftData

@MainActor
final class SchedulerService {
    private var tasks: [UUID: Task<Void, Never>] = [:]
    private var snoozeUntil: [UUID: Date] = [:]
    private var modelContext: ModelContext?
    private var wakeObserver: NSObjectProtocol?

    private let overlayWindowService: OverlayWindowService

    init(overlayWindowService: OverlayWindowService? = nil) {
        self.overlayWindowService = overlayWindowService ?? OverlayWindowService.shared
    }

    func start(modelContext: ModelContext) {
        self.modelContext = modelContext
        refreshAllReminders()

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshAllReminders()
            }
        }
    }

    func stop() {
        cancelAllTasks()
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
    }

    func refreshAllReminders() {
        guard let modelContext else { return }

        cancelAllTasks()

        let descriptor = FetchDescriptor<Reminder>(
            sortBy: [SortDescriptor(\.createdAt)]
        )

        guard let reminders = try? modelContext.fetch(descriptor) else { return }

        for reminder in reminders where reminder.isEnabled {
            schedule(reminder)
        }
    }

    func refreshReminder(id: UUID) {
        tasks[id]?.cancel()
        tasks[id] = nil

        guard
            let modelContext,
            let reminder = fetchReminder(id: id, in: modelContext),
            reminder.isEnabled
        else {
            return
        }

        schedule(reminder)
    }

    func snooze(reminderID: UUID) {
        guard let settings = currentSettings() else { return }
        snoozeUntil[reminderID] = Date().addingTimeInterval(TimeInterval(settings.globalSnoozeMinutes * 60))
        refreshReminder(id: reminderID)
    }

    func fireNow(reminderID: UUID) {
        guard
            let modelContext,
            let reminder = fetchReminder(id: reminderID, in: modelContext),
            let settings = currentSettings()
        else {
            return
        }

        deliver(reminder: reminder, settings: settings)
    }

    private func schedule(_ reminder: Reminder) {
        let reminderID = reminder.id

        tasks[reminderID] = Task { [weak self] in
            guard let self else { return }

            while !Task.isCancelled {
                let snapshot = await MainActor.run { () -> (Reminder?, AppSettings?) in
                    guard
                        let modelContext = self.modelContext,
                        let reminder = self.fetchReminder(id: reminderID, in: modelContext),
                        reminder.isEnabled
                    else {
                        return (nil, nil)
                    }
                    return (reminder, self.currentSettings())
                }

                guard let reminder = snapshot.0, let settings = snapshot.1 else {
                    break
                }

                if let snoozeDate = await MainActor.run(body: { self.snoozeUntil[reminderID] }) {
                    if Date() < snoozeDate {
                        let remaining = snoozeDate.timeIntervalSinceNow
                        try? await Task.sleep(for: .seconds(max(1, remaining)))
                        continue
                    } else {
                        await MainActor.run {
                            self.snoozeUntil[reminderID] = nil
                        }
                    }
                }

                if DateHelpers.shouldFireNow(reminder: reminder) {
                    await MainActor.run {
                        self.deliver(reminder: reminder, settings: settings)
                    }

                    let interval = Duration.seconds(max(60, reminder.intervalMinutes * 60))
                    try? await Task.sleep(for: interval)
                } else {
                    let wait = DateHelpers.timeUntilNextActiveWindow(reminder: reminder)
                    try? await Task.sleep(for: wait)
                }
            }
        }
    }

    private func deliver(reminder: Reminder, settings: AppSettings) {
        overlayWindowService.show(
            reminder: reminder,
            settings: settings,
            onSnooze: { [weak self] in
                self?.snooze(reminderID: reminder.id)
            },
            onDismiss: {}
        )
    }

    private func fetchReminder(id: UUID, in context: ModelContext) -> Reminder? {
        let descriptor = FetchDescriptor<Reminder>(
            predicate: #Predicate { $0.id == id }
        )
        return try? context.fetch(descriptor).first
    }

    private func currentSettings() -> AppSettings? {
        guard let modelContext else { return nil }
        return AppSettings.fetchOrCreate(in: modelContext)
    }

    private func cancelAllTasks() {
        tasks.values.forEach { $0.cancel() }
        tasks.removeAll()
    }
}

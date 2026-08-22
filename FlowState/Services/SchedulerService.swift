import AppKit
import Foundation
import SwiftData

@MainActor
final class SchedulerService {
    private var timers: [UUID: DispatchSourceTimer] = [:]
    private var snoozeUntil: [UUID: Date] = [:]
    private var lastFired: [UUID: Date] = [:]
    private var modelContext: ModelContext?
    private var wakeObserver: NSObjectProtocol?
    private var hasStarted = false

    private let overlayWindowService: OverlayWindowService

    init(overlayWindowService: OverlayWindowService? = nil) {
        self.overlayWindowService = overlayWindowService ?? OverlayWindowService.shared
    }

    func start(modelContext: ModelContext) {
        print("[STARTUP] start(modelContext:) — scheduler starting")
        self.modelContext = modelContext
        hasStarted = true

        // Brief delay so SwiftData can finish loading persisted reminders on launch
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            print("[STARTUP] start(modelContext:) — 500ms delay done, refreshing all reminders")
            self?.refreshAllReminders()
        }

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                print("[SYSTEM WAKE] didWakeNotification — refreshing all reminders")
                self?.refreshAllReminders()
            }
        }
    }

    func stop() {
        print("[STOP] stop() — cancelling all timers")
        cancelAllTimers()
        hasStarted = false
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
    }

    func refreshAllReminders() {
        guard hasStarted, modelContext != nil else {
            print("[REFRESH ALL] refreshAllReminders() — skipped (hasStarted=\(hasStarted), modelContext=\(modelContext != nil))")
            return
        }

        cancelAllTimers()

        guard let modelContext else { return }
        let reminders = fetchAllReminders(in: modelContext)
        let enabled = reminders.filter(\.isEnabled)

        print("[REFRESH ALL] refreshAllReminders() — fetched \(reminders.count) reminder(s), \(enabled.count) enabled")
        for (index, reminder) in reminders.enumerated() {
            let inWindow = DateHelpers.shouldFireNow(reminder: reminder)
            print("[REFRESH ALL]   [\(index)] \"\(reminder.title)\" id=\(reminder.id.uuidString.prefix(8)) enabled=\(reminder.isEnabled) interval=\(reminder.intervalMinutes)m days=\(reminder.activeDaysDescription) window=\(reminder.activeWindowDescription) inWindow=\(inWindow)")
        }

        var stagger: TimeInterval = 0
        for reminder in enabled {
            scheduleTimer(for: reminder, initialStagger: stagger)
            stagger += 0.5
        }

        print("[REFRESH ALL] refreshAllReminders() — active timers now: \(timers.count) → \(Array(timers.keys.map { $0.uuidString.prefix(8) }))")
    }

    func refreshReminder(id: UUID) {
        print("[EDITING REMINDER] refreshReminder(id:) — id=\(id.uuidString.prefix(8))")
        cancelTimer(id: id)

        guard
            let modelContext,
            let reminder = fetchReminder(id: id, in: modelContext),
            reminder.isEnabled
        else {
            print("[EDITING REMINDER] refreshReminder(id:) — not found or disabled, no timer created")
            return
        }

        scheduleTimer(for: reminder)
    }

    func snooze(reminderID: UUID) {
        guard let settings = currentSettings() else {
            print("[SNOOZE] snooze(reminderID:) — no settings, aborting")
            return
        }
        let until = Date().addingTimeInterval(TimeInterval(settings.globalSnoozeMinutes * 60))
        snoozeUntil[reminderID] = until
        print("[SNOOZE] snooze(reminderID:) — id=\(reminderID.uuidString.prefix(8)) until=\(until)")
        refreshReminder(id: reminderID)
    }

    func fireNow(reminderID: UUID) {
        print("[FIRE NOW] fireNow(reminderID:) — id=\(reminderID.uuidString.prefix(8))")
        guard
            let modelContext,
            let reminder = fetchReminder(id: reminderID, in: modelContext),
            let settings = currentSettings()
        else {
            print("[FIRE NOW] fireNow(reminderID:) — fetch failed")
            return
        }

        deliver(reminder: reminder, settings: settings)
    }

    // MARK: - Timer Scheduling

    /// Creates a one-shot DispatchSourceTimer. The system wakes the app only when the
    /// deadline is reached — no polling loop. After each fire, the timer is rescheduled.
    private func scheduleTimer(for reminder: Reminder, initialStagger: TimeInterval = 0) {
        let reminderID = reminder.id
        cancelTimer(id: reminderID)

        guard reminder.isEnabled else {
            print("[SCHEDULE TIMER] scheduleTimer(for:) — \"\(reminder.title)\" disabled, skipping")
            return
        }

        let baseDelay = nextFireDelay(for: reminder)
        let delay = baseDelay + initialStagger

        print("[SCHEDULE TIMER] scheduleTimer(for:) — \"\(reminder.title)\" id=\(reminderID.uuidString.prefix(8)) delay=\(String(format: "%.1f", delay))s (base=\(String(format: "%.1f", baseDelay))s + stagger=\(String(format: "%.1f", initialStagger))s) interval=\(reminder.intervalMinutes)m")

        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + delay, leeway: .seconds(1))
        timer.setEventHandler { [weak self] in
            self?.handleTimerFire(reminderID: reminderID)
        }
        timers[reminderID] = timer
        timer.resume()
        print("[SCHEDULE TIMER] scheduleTimer(for:) — timer resumed for \"\(reminder.title)\"; total active=\(timers.count)")
    }

    /// Computes seconds until this reminder should next be evaluated.
    private func nextFireDelay(for reminder: Reminder) -> TimeInterval {
        let now = Date()
        let reminderID = reminder.id

        if let snoozeDate = snoozeUntil[reminderID], now < snoozeDate {
            let delay = max(1, snoozeDate.timeIntervalSince(now))
            print("[NEXT FIRE DELAY] nextFireDelay(for:) — \"\(reminder.title)\" snoozed, delay=\(String(format: "%.1f", delay))s")
            return delay
        }

        if DateHelpers.shouldFireNow(reminder: reminder) {
            let intervalSeconds = TimeInterval(max(60, reminder.intervalMinutes * 60))
            if let lastFire = lastFired[reminderID] {
                let nextFire = lastFire.addingTimeInterval(intervalSeconds)
                if nextFire > now {
                    let delay = nextFire.timeIntervalSince(now)
                    print("[NEXT FIRE DELAY] nextFireDelay(for:) — \"\(reminder.title)\" in window, waiting for interval, delay=\(String(format: "%.1f", delay))s (lastFired=\(lastFire))")
                    return delay
                }
            }
            print("[NEXT FIRE DELAY] nextFireDelay(for:) — \"\(reminder.title)\" in window, fire ASAP (delay=0)")
            return 0
        }

        let nextStart = DateHelpers.nextActiveWindowStart(reminder: reminder, from: now)
        let delay = max(1, nextStart.timeIntervalSince(now))
        let today = DateHelpers.weekdayIndex(for: now)
        print("[NEXT FIRE DELAY] nextFireDelay(for:) — \"\(reminder.title)\" OUTSIDE WINDOW — days=\(reminder.activeDaysDescription) (today weekdayIndex=\(today)) window=\(reminder.activeWindowDescription) nextStart=\(nextStart) delay=\(String(format: "%.1f", delay))s (~\(String(format: "%.1f", delay / 3600))h)")
        return delay
    }

    private func handleTimerFire(reminderID: UUID) {
        print("[TIMER FIRE] handleTimerFire(reminderID:) — id=\(reminderID.uuidString.prefix(8))")

        guard
            let modelContext,
            let reminder = fetchReminder(id: reminderID, in: modelContext),
            let settings = currentSettings()
        else {
            print("[TIMER FIRE] handleTimerFire(reminderID:) — fetch failed, cancelling timer")
            cancelTimer(id: reminderID)
            return
        }

        print("[TIMER FIRE] handleTimerFire(reminderID:) — \"\(reminder.title)\" enabled=\(reminder.isEnabled) interval=\(reminder.intervalMinutes)m")

        guard reminder.isEnabled else {
            print("[TIMER FIRE] handleTimerFire(reminderID:) — disabled, cancelling timer")
            cancelTimer(id: reminderID)
            return
        }

        let now = Date()

        if let snoozeDate = snoozeUntil[reminderID] {
            if now < snoozeDate {
                print("[TIMER FIRE] handleTimerFire(reminderID:) — still snoozed until \(snoozeDate), rescheduling")
                scheduleTimer(for: reminder)
                return
            }
            snoozeUntil[reminderID] = nil
            print("[TIMER FIRE] handleTimerFire(reminderID:) — snooze expired")
        }

        guard DateHelpers.shouldFireNow(reminder: reminder) else {
            print("[TIMER FIRE] handleTimerFire(reminderID:) — outside active window, rescheduling")
            scheduleTimer(for: reminder)
            return
        }

        let intervalSeconds = TimeInterval(max(60, reminder.intervalMinutes * 60))
        if let lastFire = lastFired[reminderID] {
            let elapsed = now.timeIntervalSince(lastFire)
            if elapsed < intervalSeconds - 1 {
                print("[TIMER FIRE] handleTimerFire(reminderID:) — interval not elapsed yet (elapsed=\(String(format: "%.1f", elapsed))s < \(intervalSeconds)s), rescheduling")
                scheduleTimer(for: reminder)
                return
            }
        }

        print("[TIMER FIRE] handleTimerFire(reminderID:) — DELIVERING \"\(reminder.title)\"")
        lastFired[reminderID] = now
        deliver(reminder: reminder, settings: settings)
        scheduleTimer(for: reminder)
    }

    private func deliver(reminder: Reminder, settings: AppSettings) {
        print("[DELIVER] deliver(reminder:) — \"\(reminder.title)\" id=\(reminder.id.uuidString.prefix(8))")
        overlayWindowService.show(
            reminder: reminder,
            settings: settings,
            onSnooze: { [weak self] in
                self?.snooze(reminderID: reminder.id)
            },
            onDismiss: {}
        )
    }

    // MARK: - Helpers

    private func cancelTimer(id: UUID) {
        if timers[id] != nil {
            print("[CANCEL TIMER] cancelTimer(id:) — id=\(id.uuidString.prefix(8))")
        }
        timers[id]?.cancel()
        timers[id] = nil
    }

    private func cancelAllTimers() {
        if !timers.isEmpty {
            print("[CANCEL ALL] cancelAllTimers() — cancelling \(timers.count) timer(s)")
        }
        for timer in timers.values {
            timer.cancel()
        }
        timers.removeAll()
    }

    private func fetchReminder(id: UUID, in context: ModelContext) -> Reminder? {
        let descriptor = FetchDescriptor<Reminder>(
            predicate: #Predicate { $0.id == id }
        )
        let result = try? context.fetch(descriptor).first
        if result == nil {
            print("[FETCH] fetchReminder(id:) — nil for id=\(id.uuidString.prefix(8))")
        }
        return result
    }

    private func fetchAllReminders(in context: ModelContext) -> [Reminder] {
        let descriptor = FetchDescriptor<Reminder>(
            sortBy: [SortDescriptor(\.createdAt)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }

    private func currentSettings() -> AppSettings? {
        guard let modelContext else { return nil }
        return AppSettings.fetchOrCreate(in: modelContext)
    }
}

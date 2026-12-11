import AppKit
import Foundation
import SwiftData

@MainActor
final class SchedulerService {
    private var timers: [UUID: DispatchSourceTimer] = [:]
    /// One-shot snooze timers, independent of the regular schedule in `timers`.
    private var snoozeTimers: [UUID: DispatchSourceTimer] = [:]
    private var lastFired: [UUID: Date] = [:]
    private var plannedFireTimes: [UUID: Date] = [:]
    private var modelContext: ModelContext?
    private var wakeObserver: NSObjectProtocol?
    private var hasStarted = false

    /// A snooze due this close to a regular delivery of the same reminder is dropped.
    static let snoozeCollisionWindow: TimeInterval = 60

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
        for id in Array(snoozeTimers.keys) {
            cancelSnooze(id: id)
        }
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
        plannedFireTimes.removeAll()

        guard let modelContext else { return }
        let reminders = fetchAllReminders(in: modelContext)
        let enabled = reminders.filter(\.isEnabled)

        print("[REFRESH ALL] refreshAllReminders() — fetched \(reminders.count) reminder(s), \(enabled.count) enabled")
        for (index, reminder) in reminders.enumerated() {
            let inWindow = DateHelpers.shouldFireNow(reminder: reminder)
            print("[REFRESH ALL]   [\(index)] \"\(reminder.title)\" id=\(reminder.id.uuidString.prefix(8)) enabled=\(reminder.isEnabled) interval=\(reminder.intervalMinutes)m days=\(reminder.activeDaysDescription) window=\(reminder.activeWindowDescription) inWindow=\(inWindow)")
        }

        // Schedule in creation order so overlap separation is applied consistently.
        for reminder in enabled {
            scheduleTimer(for: reminder)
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
            cancelSnooze(id: id)
            return
        }

        scheduleTimer(for: reminder)
    }

    /// Re-shows the reminder after the snooze duration. The regular timer and
    /// `lastFired` are left alone, so the reminder's interval does not shift.
    func snooze(reminderID: UUID) {
        guard let settings = currentSettings() else {
            print("[SNOOZE] snooze(reminderID:) — no settings, aborting")
            return
        }
        cancelSnooze(id: reminderID)

        let delay = TimeInterval(settings.snoozeDurationMinutes * 60)
        let timer = DispatchSource.makeTimerSource(queue: .main)
        // Wall clock, so time spent asleep counts toward the snooze.
        timer.schedule(wallDeadline: .now() + delay, leeway: .seconds(1))
        timer.setEventHandler { [weak self] in
            self?.handleSnoozeFire(reminderID: reminderID)
        }
        snoozeTimers[reminderID] = timer
        timer.resume()
        print("[SNOOZE] snooze(reminderID:) — id=\(reminderID.uuidString.prefix(8)) delay=\(delay)s")
    }

    private func handleSnoozeFire(reminderID: UUID) {
        cancelSnooze(id: reminderID)

        guard
            let modelContext,
            let reminder = fetchReminder(id: reminderID, in: modelContext),
            reminder.isEnabled,
            let settings = currentSettings()
        else {
            print("[SNOOZE] handleSnoozeFire — reminder gone or disabled, dropping")
            return
        }

        // A planned time outside the active window is only a re-check, not a delivery.
        let nextRegular = plannedFireTimes[reminderID].flatMap {
            DateHelpers.shouldFireNow(reminder: reminder, at: $0) ? $0 : nil
        }

        if Self.snoozeCollides(at: Date(), lastRegular: lastFired[reminderID], nextRegular: nextRegular) {
            print("[SNOOZE] handleSnoozeFire — \"\(reminder.title)\" coincides with regular reminder, dropping snooze")
            return
        }

        print("[SNOOZE] handleSnoozeFire — DELIVERING \"\(reminder.title)\"")
        deliver(reminder: reminder, settings: settings)
    }

    /// True when the regular reminder was just delivered or is about to be.
    static func snoozeCollides(at now: Date, lastRegular: Date?, nextRegular: Date?) -> Bool {
        if let lastRegular, now.timeIntervalSince(lastRegular) < snoozeCollisionWindow {
            return true
        }
        if let nextRegular, nextRegular.timeIntervalSince(now) < snoozeCollisionWindow {
            return true
        }
        return false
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
    private func scheduleTimer(for reminder: Reminder) {
        let reminderID = reminder.id
        cancelTimer(id: reminderID)
        plannedFireTimes[reminderID] = nil

        guard reminder.isEnabled else {
            print("[SCHEDULE TIMER] scheduleTimer(for:) — \"\(reminder.title)\" disabled, skipping")
            return
        }

        let baseDelay = nextFireDelay(for: reminder)
        let naturalFireDate = Date().addingTimeInterval(baseDelay)
        let adjustedFireDate = adjustedFireDate(natural: naturalFireDate, excluding: reminderID)
        let delay = max(0, adjustedFireDate.timeIntervalSinceNow)

        plannedFireTimes[reminderID] = adjustedFireDate

        print("[SCHEDULE TIMER] scheduleTimer(for:) — \"\(reminder.title)\" id=\(reminderID.uuidString.prefix(8)) delay=\(String(format: "%.1f", delay))s (natural=\(naturalFireDate), adjusted=\(adjustedFireDate)) interval=\(reminder.intervalMinutes)m")

        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + delay, leeway: .seconds(1))
        timer.setEventHandler { [weak self] in
            self?.handleTimerFire(reminderID: reminderID)
        }
        timers[reminderID] = timer
        timer.resume()
        print("[SCHEDULE TIMER] scheduleTimer(for:) — timer resumed for \"\(reminder.title)\"; total active=\(timers.count)")
    }

    /// Pushes a fire time forward so it does not land within the overlap separation
    /// window of another reminder's planned or very recent fire time.
    private func adjustedFireDate(natural: Date, excluding reminderID: UUID) -> Date {
        guard let settings = currentSettings() else { return natural }

        let separation = TimeInterval(settings.overlapSeparationMinutes * 60)
        var candidate = natural

        while true {
            var pushed = false

            for (otherID, otherTime) in plannedFireTimes where otherID != reminderID {
                if abs(otherTime.timeIntervalSince(candidate)) < separation {
                    let pushedTime = otherTime.addingTimeInterval(separation)
                    if pushedTime > candidate {
                        candidate = pushedTime
                        pushed = true
                    }
                }
            }

            let now = Date()
            for (otherID, lastFire) in lastFired where otherID != reminderID {
                guard now.timeIntervalSince(lastFire) < separation * 2 else { continue }
                if abs(lastFire.timeIntervalSince(candidate)) < separation {
                    let pushedTime = lastFire.addingTimeInterval(separation)
                    if pushedTime > candidate {
                        candidate = pushedTime
                        pushed = true
                    }
                }
            }

            if !pushed { break }
        }

        if candidate != natural {
            print("[OVERLAP] adjustedFireDate — shifted by \(String(format: "%.0f", candidate.timeIntervalSince(natural)))s to avoid overlap")
        }

        return candidate
    }

    /// Computes seconds until this reminder should next be evaluated.
    private func nextFireDelay(for reminder: Reminder) -> TimeInterval {
        let now = Date()
        let reminderID = reminder.id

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

        let separation = TimeInterval(settings.overlapSeparationMinutes * 60)
        if lastFired.contains(where: { otherID, otherFire in
            otherID != reminderID && now.timeIntervalSince(otherFire) < separation
        }) {
            print("[TIMER FIRE] handleTimerFire(reminderID:) — another reminder fired recently, delaying to avoid overlap")
            scheduleTimer(for: reminder)
            return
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
        plannedFireTimes[id] = nil
    }

    private func cancelSnooze(id: UUID) {
        snoozeTimers[id]?.cancel()
        snoozeTimers[id] = nil
    }

    private func cancelAllTimers() {
        if !timers.isEmpty {
            print("[CANCEL ALL] cancelAllTimers() — cancelling \(timers.count) timer(s)")
        }
        for timer in timers.values {
            timer.cancel()
        }
        timers.removeAll()
        plannedFireTimes.removeAll()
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

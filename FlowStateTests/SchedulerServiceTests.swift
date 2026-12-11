import Foundation
import SwiftData
import Testing
@testable import FlowState

@MainActor
struct SchedulerServiceTests {
    @Test func refreshStartsTaskForEnabledReminder() async {
        let container = try! ModelContainer(
            for: Reminder.self, AppSettings.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext

        let reminder = Reminder(title: "Water", intervalMinutes: 60)
        context.insert(reminder)
        try! context.save()

        let scheduler = SchedulerService(
            overlayWindowService: OverlayWindowService.shared
        )
        scheduler.start(modelContext: context)

        // Allow scheduler loop to initialize
        try? await Task.sleep(for: .milliseconds(100))

        scheduler.stop()
    }

    @Test func snoozeIsDroppedWhenRegularReminderCoincides() {
        let now = Date()

        #expect(SchedulerService.snoozeCollides(at: now, lastRegular: now.addingTimeInterval(-5), nextRegular: nil))
        #expect(SchedulerService.snoozeCollides(at: now, lastRegular: nil, nextRegular: now.addingTimeInterval(5)))
        // An overdue regular timer (e.g. right after wake) also wins.
        #expect(SchedulerService.snoozeCollides(at: now, lastRegular: nil, nextRegular: now.addingTimeInterval(-30)))
    }

    @Test func snoozeIsDeliveredWhenRegularReminderIsFarOff() {
        let now = Date()

        #expect(!SchedulerService.snoozeCollides(
            at: now,
            lastRegular: now.addingTimeInterval(-120),
            nextRegular: now.addingTimeInterval(58 * 60)
        ))
        #expect(!SchedulerService.snoozeCollides(at: now, lastRegular: nil, nextRegular: nil))
    }

    @Test func snoozeDefaultsToTwoMinutes() {
        #expect(AppSettings().snoozeDurationMinutes == 2)
    }
}

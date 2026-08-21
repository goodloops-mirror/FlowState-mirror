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
}

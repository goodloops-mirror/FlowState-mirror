import SwiftData
import SwiftUI

@main
struct FlowStateApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appEnvironment = AppEnvironment()

    private var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Reminder.self,
            AppSettings.self
        ])
        let configuration = ModelConfiguration(isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        MenuBarExtra("FlowState", systemImage: "drop.fill") {
            RootView()
                .environment(\.appEnvironment, appEnvironment)
                .modelContainer(sharedModelContainer)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct RootView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.appEnvironment) private var appEnvironment

    var body: some View {
        ReminderListView()
            .task {
                await appEnvironment?.bootstrap(modelContext: modelContext)
            }
    }
}

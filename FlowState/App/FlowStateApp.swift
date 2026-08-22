import SwiftData
import SwiftUI

@main
struct FlowStateApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appEnvironment: AppEnvironment

    private let sharedModelContainer: ModelContainer

    init() {
        let container: ModelContainer = {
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

        let environment = AppEnvironment()
        sharedModelContainer = container
        _appEnvironment = StateObject(wrappedValue: environment)

        // Bootstrap at launch — MenuBarExtra content only loads when the user
        // opens the popover, so we must not rely on RootView.task for this.
        Task { @MainActor in
            print("[STARTUP] FlowStateApp.init — bootstrapping scheduler at launch")
            await environment.bootstrap(modelContext: container.mainContext)
        }
    }

    var body: some Scene {
        MenuBarExtra("FlowState", image: "AppImage") {
            RootView()
                .environment(\.appEnvironment, appEnvironment)
                .modelContainer(sharedModelContainer)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct RootView: View {
    var body: some View {
        ReminderListView()
    }
}

import SwiftData
import SwiftUI

@MainActor
final class AppEnvironment: ObservableObject {
    let schedulerService = SchedulerService()

    private(set) var isBootstrapped = false

    func bootstrap(modelContext: ModelContext) async {
        guard !isBootstrapped else { return }

        _ = AppSettings.fetchOrCreate(in: modelContext)
        schedulerService.start(modelContext: modelContext)
        isBootstrapped = true
    }
}

struct AppEnvironmentKey: EnvironmentKey {
    static let defaultValue: AppEnvironment? = nil
}

extension EnvironmentValues {
    var appEnvironment: AppEnvironment? {
        get { self[AppEnvironmentKey.self] }
        set { self[AppEnvironmentKey.self] = newValue }
    }
}

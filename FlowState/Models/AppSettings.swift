import Foundation
import SwiftData

@Model
final class AppSettings {
    @Attribute(.unique) var id: UUID
    var launchAtLogin: Bool
    var globalSnoozeMinutes: Int
    var playSoundOnNotification: Bool
    var overlayAutoDismissSeconds: Int

    // Kept for SwiftData compatibility with earlier builds; unused.
    var defaultNotificationStyleRaw: String

    init(
        id: UUID = UUID(),
        launchAtLogin: Bool = false,
        globalSnoozeMinutes: Int = 10,
        playSoundOnNotification: Bool = true,
        overlayAutoDismissSeconds: Int = 30
    ) {
        self.id = id
        self.launchAtLogin = launchAtLogin
        self.globalSnoozeMinutes = globalSnoozeMinutes
        self.playSoundOnNotification = playSoundOnNotification
        self.overlayAutoDismissSeconds = overlayAutoDismissSeconds
        self.defaultNotificationStyleRaw = "overlay"
    }

    static func fetchOrCreate(in context: ModelContext) -> AppSettings {
        let descriptor = FetchDescriptor<AppSettings>()
        if let existing = try? context.fetch(descriptor).first {
            // Migrate early installs that still have the original 8s default.
            if existing.overlayAutoDismissSeconds == 8 {
                existing.overlayAutoDismissSeconds = 30
                try? context.save()
            }
            return existing
        }

        let settings = AppSettings()
        context.insert(settings)
        try? context.save()
        return settings
    }
}

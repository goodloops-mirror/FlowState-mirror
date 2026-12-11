import Foundation
import SwiftData

@Model
final class AppSettings {
    @Attribute(.unique) var id: UUID
    var launchAtLogin: Bool
    // Kept for SwiftData compatibility with earlier builds; unused.
    var globalSnoozeMinutes: Int
    var snoozeDurationMinutes: Int = 2
    var playSoundOnNotification: Bool
    var overlayAutoDismissSeconds: Int
    var overlapSeparationMinutes: Int = 2

    // Kept for SwiftData compatibility with earlier builds; unused.
    var defaultNotificationStyleRaw: String

    init(
        id: UUID = UUID(),
        launchAtLogin: Bool = false,
        snoozeDurationMinutes: Int = 2,
        playSoundOnNotification: Bool = true,
        overlayAutoDismissSeconds: Int = 30,
        overlapSeparationMinutes: Int = 2
    ) {
        self.id = id
        self.launchAtLogin = launchAtLogin
        self.globalSnoozeMinutes = 10
        self.snoozeDurationMinutes = snoozeDurationMinutes
        self.playSoundOnNotification = playSoundOnNotification
        self.overlayAutoDismissSeconds = overlayAutoDismissSeconds
        self.overlapSeparationMinutes = overlapSeparationMinutes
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
            if existing.overlapSeparationMinutes < 1 || existing.overlapSeparationMinutes > 3 {
                existing.overlapSeparationMinutes = 2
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

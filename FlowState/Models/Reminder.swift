import Foundation
import SwiftData

@Model
final class Reminder {
    @Attribute(.unique) var id: UUID
    var title: String
    var message: String?
    var icon: String
    var intervalMinutes: Int
    var activeStartTime: Date
    var activeEndTime: Date
    var activeDays: [Int]
    var isEnabled: Bool
    var playSound: Bool = false
    var notificationStyleRaw: String
    var createdAt: Date

    var notificationStyle: NotificationStyle {
        get { NotificationStyle(rawValue: notificationStyleRaw) ?? .overlay }
        set { notificationStyleRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        title: String,
        message: String? = nil,
        icon: String = "bell.fill",
        intervalMinutes: Int = 60,
        activeStartTime: Date = DateHelpers.time(hour: 9, minute: 0),
        activeEndTime: Date = DateHelpers.time(hour: 17, minute: 0),
        activeDays: [Int] = [1, 2, 3, 4, 5, 6, 7],
        isEnabled: Bool = true,
        playSound: Bool = false,
        notificationStyle: NotificationStyle = .overlay,
        createdAt: Date = .now
    ) {
        self.id = id
        self.title = title
        self.message = message
        self.icon = icon
        self.intervalMinutes = intervalMinutes
        self.activeStartTime = activeStartTime
        self.activeEndTime = activeEndTime
        self.activeDays = activeDays
        self.isEnabled = isEnabled
        self.playSound = playSound
        self.notificationStyleRaw = notificationStyle.rawValue
        self.createdAt = createdAt
    }
}

extension Reminder {
    var intervalDescription: String {
        if intervalMinutes < 60 {
            return "Every \(intervalMinutes)m"
        }
        if intervalMinutes % 60 == 0 {
            let hours = intervalMinutes / 60
            return "Every \(hours)h"
        }
        let hours = intervalMinutes / 60
        let minutes = intervalMinutes % 60
        return "Every \(hours)h \(minutes)m"
    }

    var activeWindowDescription: String {
        let start = DateHelpers.formattedTime(activeStartTime)
        let end = DateHelpers.formattedTime(activeEndTime)
        return "\(start) – \(end)"
    }

    var activeDaysDescription: String {
        DateHelpers.activeDaysDescription(activeDays)
    }
}

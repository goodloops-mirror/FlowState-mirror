import Foundation

struct PresetReminder: Identifiable {
    let id = UUID()
    let title: String
    let message: String
    let icon: String
    let intervalMinutes: Int

    func makeReminder() -> Reminder {
        Reminder(
            title: title,
            message: message,
            icon: icon,
            intervalMinutes: intervalMinutes
        )
    }
}

enum PresetReminders {
    static let all: [PresetReminder] = [
        PresetReminder(
            title: "Drink Water",
            message: "Stay hydrated — grab a glass of water.",
            icon: "drop.fill",
            intervalMinutes: 60
        ),
        PresetReminder(
            title: "Stretch",
            message: "Take a moment to stretch your body.",
            icon: "figure.flexibility",
            intervalMinutes: 90
        ),
        PresetReminder(
            title: "Rest Eyes",
            message: "Look at something 6 meters away for 20 seconds.",
            icon: "eye.fill",
            intervalMinutes: 20
        ),
        PresetReminder(
            title: "Stand Up",
            message: "Stand up and move around for a minute.",
            icon: "figure.stand",
            intervalMinutes: 45
        ),
        PresetReminder(
            title: "Breathe",
            message: "Take five slow, deep breaths.",
            icon: "wind",
            intervalMinutes: 120
        )
    ]
}

import Foundation
import os
import UserNotifications

/// Separate from MainActor so UNUserNotificationCenter can invoke ObjC delegate
/// methods reliably on macOS (MainActor-isolated NSObject delegates often break
/// foreground banner presentation for menu bar apps).
final class NotificationCenterBridge: NSObject, UNUserNotificationCenterDelegate {
    var onSnooze: ((UUID) -> Void)?

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        defer { completionHandler() }

        guard
            response.actionIdentifier == NotificationAction.snooze.rawValue,
            let reminderIDString = response.notification.request.content.userInfo[NotificationUserInfoKey.reminderID] as? String,
            let reminderID = UUID(uuidString: reminderIDString)
        else {
            return
        }

        onSnooze?(reminderID)
    }
}

@MainActor
final class NotificationService {
    static let shared = NotificationService()

    private let center = UNUserNotificationCenter.current()
    private let bridge = NotificationCenterBridge()
    private let logger = Logger(subsystem: "com.flowstate.app", category: "Notifications")
    private weak var schedulerService: SchedulerService?

    private init() {}

    func installAsDelegate() {
        bridge.onSnooze = { [weak self] reminderID in
            Task { @MainActor in
                self?.schedulerService?.snooze(reminderID: reminderID)
            }
        }
        center.delegate = bridge
        registerCategories()
    }

    func configure(schedulerService: SchedulerService) {
        self.schedulerService = schedulerService
        installAsDelegate()
    }

    func requestAuthorization() async -> Bool {
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            logger.info("Notification authorization granted: \(granted, privacy: .public)")
            return granted
        } catch {
            logger.error("Notification authorization failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    func registerCategories() {
        let snooze = UNNotificationAction(
            identifier: NotificationAction.snooze.rawValue,
            title: "Snooze",
            options: []
        )
        let done = UNNotificationAction(
            identifier: NotificationAction.done.rawValue,
            title: "Done",
            options: [.destructive]
        )
        let category = UNNotificationCategory(
            identifier: NotificationCategory.reminder.rawValue,
            actions: [snooze, done],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
    }

    func deliver(reminder: Reminder, settings: AppSettings) async {
        // Copy values before any suspension — SwiftData models are safer as snapshots.
        let payload = NotificationPayload(
            reminderID: reminder.id,
            title: reminder.title,
            body: reminder.message ?? "Time for your reminder.",
            playSound: settings.playSoundOnNotification
        )
        await deliver(payload: payload)
    }

    func deliverTestNotification() async {
        await deliver(
            payload: NotificationPayload(
                reminderID: UUID(),
                title: "FlowState Test",
                body: "System notifications are working.",
                playSound: true
            )
        )
    }

    private func deliver(payload: NotificationPayload) async {
        installAsDelegate()

        let status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined {
            let granted = await requestAuthorization()
            guard granted else {
                logger.error("Cannot deliver system notification — permission denied")
                return
            }
        } else if status != .authorized && status != .provisional {
            logger.error("Cannot deliver system notification — authorization status \(status.rawValue, privacy: .public)")
            return
        }

        let content = UNMutableNotificationContent()
        content.title = payload.title
        content.body = payload.body
        content.categoryIdentifier = NotificationCategory.reminder.rawValue
        content.threadIdentifier = payload.reminderID.uuidString
        content.userInfo = [NotificationUserInfoKey.reminderID: payload.reminderID.uuidString]
        if payload.playSound {
            content.sound = .default
        }

        // Short delay + explicit callback API is the most reliable path for
        // accessory / menu bar apps on macOS.
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(
            identifier: "\(payload.reminderID.uuidString)-\(UUID().uuidString)",
            content: content,
            trigger: trigger
        )

        let error = await withCheckedContinuation { (continuation: CheckedContinuation<Error?, Never>) in
            center.add(request) { error in
                continuation.resume(returning: error)
            }
        }

        if let error {
            logger.error("Failed to schedule system notification: \(error.localizedDescription, privacy: .public)")
        } else {
            logger.info("Scheduled system notification for \(payload.title, privacy: .public)")
        }
    }
}

private struct NotificationPayload {
    let reminderID: UUID
    let title: String
    let body: String
    let playSound: Bool
}

private enum NotificationCategory: String {
    case reminder
}

private enum NotificationAction: String {
    case snooze = "SNOOZE_ACTION"
    case done = "DONE_ACTION"
}

enum NotificationUserInfoKey {
    static let reminderID = "reminderID"
}

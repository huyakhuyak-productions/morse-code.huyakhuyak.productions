import Foundation
import MorseCore
import UserNotifications
import os

/// Local notifications through the system's notification centre. Nothing leaves the device.
nonisolated struct SystemReminders: ReminderScheduling {
    /// Every reminder's identifier starts with this, so the app only ever touches its own.
    static let prefix = "goal-"

    private let logger = Logger(subsystem: LampLog.subsystem, category: "reminders")
    private var center: UNUserNotificationCenter { .current() }

    func authorization() async -> ReminderAuthorization {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: .undetermined
        case .denied: .denied
        default: .authorized
        }
    }

    func requestAuthorization() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound])
        } catch {
            logger.error("Notification permission request failed: \(error, privacy: .public)")
            return false
        }
    }

    func replaceAll(with requests: [ReminderRequest]) async {
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.prefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        // A reminder still sitting in Notification Center is stale once the app has been opened.
        let delivered = await center.deliveredNotifications().map(\.request.identifier).filter { $0.hasPrefix(Self.prefix) }
        center.removeDeliveredNotifications(withIdentifiers: delivered)
        for request in requests {
            let content = UNMutableNotificationContent()
            content.title = request.title
            content.body = request.body
            content.sound = .default
            // The calendar is named so a device on another calendar does not read 2026 as its own year.
            // No time zone: the reminder fires at this wall time wherever the phone is.
            var moment = DateComponents(
                year: request.day.year, month: request.day.month, day: request.day.day,
                hour: request.minutes / 60, minute: request.minutes % 60
            )
            moment.calendar = Calendar(identifier: .gregorian)
            let trigger = UNCalendarNotificationTrigger(dateMatching: moment, repeats: false)
            do {
                try await center.add(UNNotificationRequest(identifier: request.id, content: content, trigger: trigger))
            } catch {
                logger.error("Scheduling \(request.id, privacy: .public) failed: \(error, privacy: .public)")
            }
        }
    }
}

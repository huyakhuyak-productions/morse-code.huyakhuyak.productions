import Foundation
import MorseCore
import UserNotifications
import os

/// Local notifications through the system's notification centre. Nothing leaves the device.
nonisolated struct SystemReminders: ReminderScheduling {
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

    /// Adds before it removes. A request with an identifier already pending replaces that
    /// request in place, so a run cut short when iOS suspends the app leaves the old plan or a
    /// mix of old and new, never an empty schedule.
    func replaceAll(with requests: [ReminderRequest]) async {
        // A reminder still sitting in Notification Center is stale once the app has been opened.
        let delivered = await center.deliveredNotifications().map(\.request.identifier).filter { $0.hasPrefix(ReminderRequest.idPrefix) }
        center.removeDeliveredNotifications(withIdentifiers: delivered)
        for request in requests {
            let content = UNMutableNotificationContent()
            content.title = request.title
            content.body = request.body
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(dateMatching: Self.fireTime(for: request), repeats: false)
            do {
                try await center.add(UNNotificationRequest(identifier: request.id, content: content, trigger: trigger))
            } catch {
                logger.error("Scheduling \(request.id, privacy: .public) failed: \(error, privacy: .public)")
            }
        }
        let wanted = Set(requests.map(\.id))
        let stale = await center.pendingNotificationRequests().map(\.identifier)
            .filter { $0.hasPrefix(ReminderRequest.idPrefix) && !wanted.contains($0) }
        center.removePendingNotificationRequests(withIdentifiers: stale)
    }

    /// The wall time a reminder fires at, as parts with no calendar and no time zone attached.
    /// A trigger whose parts carry a calendar is pinned to the zone that calendar had when it
    /// was made: a reminder set for 19:00 in Kyiv then fires at 02:00 in Tokyo. Bare parts are
    /// read in the device's calendar and zone at the time, so the year is written in that
    /// calendar (2569 on a Buddhist device), not as the Gregorian 2026 of the day key.
    static func fireTime(for request: ReminderRequest, deviceCalendar: Calendar = .current) -> DateComponents {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = deviceCalendar.timeZone
        let day = request.day
        // Noon is far from both ends of the day, so both calendars agree which day it is.
        let noon = gregorian.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12))
        var parts = noon.map { deviceCalendar.dateComponents([.era, .year, .month, .day], from: $0) }
            ?? DateComponents(year: day.year, month: day.month, day: day.day)
        parts.hour = request.minutes / 60
        parts.minute = request.minutes % 60
        return parts
    }
}

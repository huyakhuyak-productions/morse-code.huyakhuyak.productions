import MorseCore
import Synchronization

/// Whether iOS lets the app post notifications.
nonisolated enum ReminderAuthorization: String, Sendable {
    case undetermined, authorized, denied
}

/// One reminder: a notification at `minutes` after local midnight on `day`.
nonisolated struct ReminderRequest: Equatable, Sendable {
    /// Every reminder's identifier starts with this, so the app only ever touches its own.
    static let idPrefix = "goal-"

    let id: String
    let day: DayKey
    let minutes: Int
    let title: String
    let body: String
}

/// The system's notification scheduling, behind a seam so the app's decisions can be tested.
nonisolated protocol ReminderScheduling: Sendable {
    func authorization() async -> ReminderAuthorization
    /// Shows the system prompt if it has not been answered. True when reminders are allowed.
    func requestAuthorization() async -> Bool
    /// Drops every reminder scheduled earlier and schedules exactly these.
    func replaceAll(with requests: [ReminderRequest]) async
}

/// Schedules nothing and never asks. For fixtures, so a test run cannot leave notifications
/// behind. It reports itself as refused, so nothing offers a reminder it could not deliver.
nonisolated struct NullReminders: ReminderScheduling {
    func authorization() async -> ReminderAuthorization { .denied }
    func requestAuthorization() async -> Bool { false }
    func replaceAll(with requests: [ReminderRequest]) async {}
}

/// Answers as `--reminders <state>` says: asking grants permission unless it starts out denied.
nonisolated final class ScriptedReminders: ReminderScheduling {
    private let state: Mutex<ReminderAuthorization>

    init(_ start: ReminderAuthorization) {
        state = Mutex(start)
    }

    func authorization() async -> ReminderAuthorization {
        state.withLock { $0 }
    }

    func requestAuthorization() async -> Bool {
        state.withLock { current in
            if current == .undetermined { current = .authorized }
            return current == .authorized
        }
    }

    func replaceAll(with requests: [ReminderRequest]) async {}
}

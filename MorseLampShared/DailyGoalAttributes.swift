import ActivityKit
import Foundation

/// What the daily goal Live Activity is about. The app starts and updates it; the widget
/// extension draws it. Both compile this file, so the two sides cannot drift apart.
nonisolated struct DailyGoalAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable, Sendable {
        var count: Int
        var goal: Int
        var streak: Int
    }

    /// The day the activity counts for, as `DayKey` text ("2026-11-24").
    var day: String
    /// When that day ends: the countdown runs to this instant.
    var midnight: Date
}

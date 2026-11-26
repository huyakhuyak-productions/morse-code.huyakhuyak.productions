import Foundation
import MorseCore

/// What a reminder says.
nonisolated enum ReminderCopy {
    static let title = "Morse Lamp"

    /// Today's reminder: how much is left.
    static func today(remaining: Int) -> String {
        "\(remaining) to go today."
    }

    /// A later day's reminder. `streakIfMet` is the streak that day would reach, when one is running.
    static func later(goal: Int, streakIfMet: Int?) -> String {
        if let streakIfMet {
            "\(goal) answers keep day \(streakIfMet) going."
        } else {
            "\(goal) answers today."
        }
    }
}

/// Decides which days get a reminder. Pure: the same inputs always give the same plan.
nonisolated enum ReminderPlanner {
    /// Reminders are scheduled this many days ahead, today included. After that long without
    /// opening the app they stop by themselves.
    static let horizonDays = 14

    /// One reminder per day at the learner's time, for today while the goal is open and the time
    /// has not come, and for the days after. `activityDay` is covered by the Live Activity's own
    /// alert, so it gets no notification.
    static func plan(
        log: DayLog, today: DayKey, nowMinutes: Int, settings: Settings,
        authorization: ReminderAuthorization, activityDay: DayKey?
    ) -> [ReminderRequest] {
        guard settings.reminderOn, authorization == .authorized else { return [] }
        let goal = settings.dailyGoal.rawValue
        let metToday = log.isMet(on: today)
        return (0..<horizonDays).compactMap { offset in
            let day = today.advanced(by: offset)
            guard day != activityDay else { return nil }
            let body: String
            if offset == 0 {
                guard !metToday, nowMinutes < settings.reminderMinutes else { return nil }
                body = ReminderCopy.today(remaining: max(1, goal - log.count(on: today)))
            } else if offset == 1, metToday {
                // Only tomorrow can be promised a streak, and only once today is safe.
                body = ReminderCopy.later(goal: goal, streakIfMet: log.streak(asOf: today) + 1)
            } else {
                body = ReminderCopy.later(goal: goal, streakIfMet: nil)
            }
            return ReminderRequest(id: "\(ReminderRequest.idPrefix)\(day)", day: day, minutes: settings.reminderMinutes, title: ReminderCopy.title, body: body)
        }
    }

    /// The Live Activity to show, or nil for none. Before the reminder time on an open day it is
    /// scheduled for that time; after it, it starts at once; on a finished day it is scheduled
    /// for tomorrow with an empty count.
    static func activityPlan(
        log: DayLog, today: DayKey, clock: WallClock, settings: Settings,
        authorization: ReminderAuthorization, activitiesEnabled: Bool
    ) -> ActivityPlan? {
        guard settings.reminderOn, authorization == .authorized, activitiesEnabled else { return nil }
        let goal = settings.dailyGoal.rawValue
        let streak = log.streak(asOf: today)
        let day: DayKey
        let start: Date?
        let state: DailyGoalAttributes.ContentState
        let alertBody: String
        if log.isMet(on: today) {
            day = today.advanced(by: 1)
            start = clock.date(day, minutes: settings.reminderMinutes)
            state = .init(count: 0, goal: goal, streak: streak)
            alertBody = ReminderCopy.later(goal: goal, streakIfMet: streak + 1)
        } else {
            day = today
            // Compared as instants, not as minutes of the day: the model's day can lag the clock
            // for a moment after midnight, and a start in the past would alert at once.
            let scheduled = clock.date(day, minutes: settings.reminderMinutes)
            start = scheduled > clock.now() ? scheduled : nil
            let count = log.count(on: today)
            state = .init(count: count, goal: goal, streak: streak)
            alertBody = ReminderCopy.today(remaining: max(1, goal - count))
        }
        let midnight = clock.date(day.advanced(by: 1), minutes: 0)
        // Stale only at midnight. iOS ends an activity eight hours after it starts and leaves the
        // card up for a while; marked stale then, it would say "Day over" in the afternoon.
        return ActivityPlan(day: day, start: start, staleDate: midnight, midnight: midnight, state: state, alertBody: alertBody)
    }
}

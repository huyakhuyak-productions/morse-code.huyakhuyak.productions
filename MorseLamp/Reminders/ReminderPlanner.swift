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
}

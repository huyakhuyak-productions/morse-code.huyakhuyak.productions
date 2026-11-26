/// Where the learner stands today: answers so far, the goal, and the streak behind them.
nonisolated struct DailyStatus: Equatable, Sendable {
    let count: Int
    let goal: Int
    let isMet: Bool
    let streak: Int

    /// How full the meter is, never more than 1. A met day is full whatever the goal is now:
    /// raising the goal afterwards must not leave "Done" beside a part-filled bar.
    var fraction: Double {
        isMet || goal <= 0 ? 1 : min(1, Double(count) / Double(goal))
    }
}

/// The words and figures the daily meter shows and speaks.
nonisolated enum DailyCopy {
    /// What the meter shows: the count against the goal, then one word once the day is done.
    static func count(_ status: DailyStatus) -> String {
        status.isMet ? "Done" : "\(status.count)/\(status.goal)"
    }

    /// What VoiceOver reads for the count.
    static func spoken(_ status: DailyStatus) -> String {
        status.isMet ? "Daily goal done" : "\(status.count) of \(status.goal) today"
    }

    static func streak(_ days: Int) -> String {
        days == 1 ? "1 day" : "\(days) days"
    }

    static func spokenWithStreak(_ status: DailyStatus) -> String {
        "\(spoken(status)), \(streak(status.streak))"
    }
}

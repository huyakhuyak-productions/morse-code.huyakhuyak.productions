/// Where the learner stands today: answers so far, the goal, and the streak behind them.
nonisolated struct DailyStatus: Equatable, Sendable {
    let count: Int
    let goal: Int
    let isMet: Bool
    let streak: Int

    /// How full the meter is, never more than 1.
    var fraction: Double {
        goal > 0 ? min(1, Double(count) / Double(goal)) : 1
    }
}

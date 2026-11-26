/// The words only the activity uses.
nonisolated enum GoalActivityCopy {
    static let dayOver = "Day over"
    static let dayOverShort = "Over"
    static let leftToday = "left today"

    /// What VoiceOver reads for the count. A streak of nothing is left out, as it is on screen.
    static func spoken(_ status: DailyStatus) -> String {
        status.streak > 0 ? DailyCopy.spokenWithStreak(status) : DailyCopy.spoken(status)
    }
}

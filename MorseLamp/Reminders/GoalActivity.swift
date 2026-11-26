import ActivityKit
import Foundation
import MorseCore
import os

/// The Live Activity the app wants to exist: which day it counts for, when it appears, and what
/// it shows. Pure data, made by `ReminderPlanner.activityPlan`.
nonisolated struct ActivityPlan: Equatable, Sendable {
    let day: DayKey
    /// When it appears on the Lock Screen. Nil means now.
    let start: Date?
    /// When iOS should mark it out of date: the end of the day, or eight hours after it starts,
    /// which is as long as iOS lets a Live Activity live.
    let staleDate: Date
    /// The end of `day`, where the countdown runs to.
    let midnight: Date
    let state: DailyGoalAttributes.ContentState
    /// What the alert says when a scheduled activity appears.
    let alertBody: String
}

/// The Live Activity, as the app needs it. One activity at most ever exists.
nonisolated protocol GoalActivity: Sendable {
    /// Live Activities are allowed for this app in iOS Settings.
    var isEnabled: Bool { get }
    /// Makes the phone match the plan; nil means no activity. True when an activity for the
    /// plan's day now exists, so the caller knows that day needs no notification.
    func apply(_ plan: ActivityPlan?) async -> Bool
    /// Shows a new count on an activity that is already on screen.
    func update(_ state: DailyGoalAttributes.ContentState) async
}

/// No Live Activity at all. For fixtures, so a test run leaves nothing on the simulator's Lock Screen.
nonisolated struct NullGoalActivity: GoalActivity {
    var isEnabled: Bool { false }
    func apply(_ plan: ActivityPlan?) async -> Bool { false }
    func update(_ state: DailyGoalAttributes.ContentState) async {}
}

/// ActivityKit, scheduled on the device with no push token. What was found by trying it:
/// a scheduled activity is listed as pending and ending it cancels it; a second request leaves
/// two; updating a pending activity does not change what it will show. So a pending activity
/// whose content has changed is ended and requested again.
///
/// The methods are `@concurrent` because an `Activity` is not sendable: they must run where
/// ActivityKit's own calls run, not on the caller's actor.
nonisolated struct SystemGoalActivity: GoalActivity {
    private let logger = Logger(subsystem: LampLog.subsystem, category: "activity")
    /// The last plan this process put on the phone, to leave an unchanged pending activity alone.
    private static let lastApplied = OSAllocatedUnfairLock<ActivityPlan?>(initialState: nil)

    var isEnabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    @concurrent
    func apply(_ plan: ActivityPlan?) async -> Bool {
        let existing = Activity<DailyGoalAttributes>.activities.filter { $0.activityState != .ended && $0.activityState != .dismissed }
        guard let plan, isEnabled else {
            await end(existing)
            Self.lastApplied.withLock { $0 = nil }
            return false
        }
        let content = ActivityContent(state: plan.state, staleDate: plan.staleDate)
        let sameDay = existing.filter { $0.attributes.day == plan.day.description }
        await end(existing.filter { $0.attributes.day != plan.day.description })
        // Already on the Lock Screen: a new count is an update, not a new activity with a new alert.
        if let showing = sameDay.first(where: { $0.activityState == .active || $0.activityState == .stale }) {
            await end(sameDay.filter { $0.id != showing.id })
            await showing.update(content)
            Self.lastApplied.withLock { $0 = plan }
            return true
        }
        if sameDay.count == 1, Self.lastApplied.withLock({ $0 }) == plan { return true }
        await end(sameDay)
        do {
            let attributes = DailyGoalAttributes(day: plan.day.description, midnight: plan.midnight)
            if let start = plan.start {
                let alert = AlertConfiguration(title: "\(ReminderCopy.title)", body: "\(plan.alertBody)", sound: .default)
                _ = try Activity.request(attributes: attributes, content: content, pushType: nil, style: .standard, alertConfiguration: alert, start: start)
            } else {
                _ = try Activity.request(attributes: attributes, content: content, pushType: nil)
            }
            Self.lastApplied.withLock { $0 = plan }
            return true
        } catch {
            logger.error("Live Activity request failed: \(error, privacy: .public)")
            Self.lastApplied.withLock { $0 = nil }
            return false
        }
    }

    @concurrent
    func update(_ state: DailyGoalAttributes.ContentState) async {
        for activity in Activity<DailyGoalAttributes>.activities where activity.activityState == .active {
            await activity.update(ActivityContent(state: state, staleDate: activity.content.staleDate))
        }
    }

    @concurrent
    private func end(_ activities: [Activity<DailyGoalAttributes>]) async {
        for activity in activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}

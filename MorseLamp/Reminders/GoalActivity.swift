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
    /// When iOS should mark it out of date: the end of the day.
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

/// One of the app's activities as iOS lists it, reduced to what the decision needs.
nonisolated struct LiveGoalActivity: Equatable, Sendable {
    enum Phase: Sendable {
        /// Scheduled, not on the Lock Screen yet.
        case pending
        /// On the Lock Screen, current or stale.
        case showing
        /// Ended by iOS or by the app; its card can stay up for hours.
        case ended
        /// Swiped away by the learner.
        case dismissed
    }

    let id: String
    /// The day it counts for, as `DayKey` text.
    let day: String
    let phase: Phase
}

/// What to do with the activities on the phone to make them match a plan. Pure, so every case
/// can be tested without ActivityKit.
nonisolated struct ActivityDecision: Equatable, Sendable {
    enum Step: Equatable, Sendable {
        /// Touch nothing more. `covered` says an activity stands for the plan's day.
        case leave(covered: Bool)
        /// Give the activity already on the Lock Screen the new content.
        case update(String)
        /// Request a new activity and, only once that has worked, end the ones it replaces.
        case request(replacing: [String])
    }

    /// Ended whatever else happens.
    let endNow: [String]
    let step: Step

    /// `unchanged` is true when the plan equals the last one this process put on the phone.
    static func decide(live: [LiveGoalActivity], plan: ActivityPlan?, enabled: Bool, unchanged: Bool) -> ActivityDecision {
        let inPlay = live.filter { $0.phase == .pending || $0.phase == .showing }
        // A card iOS has ended shows a frozen count: it always goes.
        let finished = live.filter { $0.phase == .ended }.map(\.id)
        guard let plan, enabled else {
            return ActivityDecision(endNow: finished + inPlay.map(\.id), step: .leave(covered: false))
        }
        let day = plan.day.description
        let otherDays = inPlay.filter { $0.day != day }.map(\.id)
        let pending = inPlay.filter { $0.day == day && $0.phase == .pending }.map(\.id)
        if let showing = inPlay.first(where: { $0.day == day && $0.phase == .showing }) {
            let spare = inPlay.filter { $0.day == day && $0.id != showing.id }.map(\.id)
            return ActivityDecision(endNow: finished + otherDays + spare, step: .update(showing.id))
        }
        // The learner swiped today's away. It has had its say; it does not come back on every launch.
        if live.contains(where: { $0.day == day && $0.phase == .dismissed }), plan.start == nil {
            return ActivityDecision(endNow: finished + otherDays + pending, step: .leave(covered: true))
        }
        if pending.count == 1, unchanged {
            return ActivityDecision(endNow: finished + otherDays, step: .leave(covered: true))
        }
        return ActivityDecision(endNow: finished + otherDays, step: .request(replacing: pending))
    }
}

/// ActivityKit, scheduled on the device with no push token. What was found by trying it:
/// a scheduled activity is listed as pending and ending it cancels it; a second request leaves
/// two; updating a pending activity does not change what it will show. So a pending activity
/// whose content has changed is replaced: the new one is requested first and the old one ended
/// only when that worked, because a request made as the app leaves the screen can be refused.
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
        let activities = Activity<DailyGoalAttributes>.activities
        let live = activities.map { LiveGoalActivity(id: $0.id, day: $0.attributes.day, phase: Self.phase($0.activityState)) }
        let decision = ActivityDecision.decide(
            live: live, plan: plan, enabled: isEnabled, unchanged: plan != nil && Self.lastApplied.withLock { $0 } == plan
        )
        await end(decision.endNow, among: activities)
        guard let plan else {
            Self.lastApplied.withLock { $0 = nil }
            return false
        }
        let content = ActivityContent(state: plan.state, staleDate: plan.staleDate)
        switch decision.step {
        case .leave(let covered):
            if !covered { Self.lastApplied.withLock { $0 = nil } }
            return covered
        case .update(let id):
            for activity in activities where activity.id == id {
                await activity.update(content)
            }
            Self.lastApplied.withLock { $0 = plan }
            return true
        case .request(let replacing):
            do {
                let attributes = DailyGoalAttributes(day: plan.day.description, midnight: plan.midnight)
                if let start = plan.start {
                    let alert = AlertConfiguration(title: "\(ReminderCopy.title)", body: "\(plan.alertBody)", sound: .default)
                    _ = try Activity.request(attributes: attributes, content: content, pushType: nil, style: .standard, alertConfiguration: alert, start: start)
                } else {
                    _ = try Activity.request(attributes: attributes, content: content, pushType: nil)
                }
                await end(replacing, among: activities)
                Self.lastApplied.withLock { $0 = plan }
                return true
            } catch {
                logger.error("Live Activity request failed: \(error, privacy: .public)")
                // What was there before still stands for the day, with an older count.
                return !replacing.isEmpty
            }
        }
    }

    @concurrent
    func update(_ state: DailyGoalAttributes.ContentState) async {
        for activity in Activity<DailyGoalAttributes>.activities where activity.activityState == .active {
            await activity.update(ActivityContent(state: state, staleDate: activity.content.staleDate))
        }
    }

    @concurrent
    private func end(_ ids: [String], among activities: [Activity<DailyGoalAttributes>]) async {
        for activity in activities where ids.contains(activity.id) {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private static func phase(_ state: ActivityState) -> LiveGoalActivity.Phase {
        switch state {
        case .pending: .pending
        case .active, .stale: .showing
        case .dismissed: .dismissed
        case .ended: .ended
        @unknown default: .ended
        }
    }
}

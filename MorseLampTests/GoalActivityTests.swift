import Foundation
import MorseCore
import Testing
@testable import MorseLamp

/// What `SystemGoalActivity` does with the activities already on the phone, decided without ActivityKit.
struct GoalActivityTests {
    private let today = "2026-11-24"
    private let noon = Date(timeIntervalSince1970: 1_795_000_000)

    private func plan(start: Date? = Date(timeIntervalSince1970: 1_795_020_000), count: Int = 12) -> ActivityPlan {
        ActivityPlan(
            day: DayKey("2026-11-24")!, start: start,
            staleDate: Date(timeIntervalSince1970: 1_795_040_000), midnight: Date(timeIntervalSince1970: 1_795_040_000),
            state: .init(count: count, goal: 30, streak: 2), alertBody: "18 to go today."
        )
    }

    private func live(_ id: String, _ phase: LiveGoalActivity.Phase, day: String? = nil) -> LiveGoalActivity {
        LiveGoalActivity(id: id, day: day ?? today, phase: phase)
    }

    @Test func nothingThereMeansARequest() {
        #expect(ActivityDecision.decide(live: [], plan: plan(), enabled: true, unchanged: false) == .init(endNow: [], step: .request(replacing: [])))
    }

    @Test func noPlanEndsEverythingLive() {
        let decision = ActivityDecision.decide(live: [live("a", .pending), live("b", .showing)], plan: nil, enabled: true, unchanged: false)
        #expect(decision == .init(endNow: ["a", "b"], step: .leave(covered: false)))
    }

    @Test func disabledEndsEverythingLive() {
        let decision = ActivityDecision.decide(live: [live("a", .pending)], plan: plan(), enabled: false, unchanged: true)
        #expect(decision == .init(endNow: ["a"], step: .leave(covered: false)))
    }

    /// Already on the Lock Screen: a new count is an update, never a second card or a second alert.
    @Test func aShowingActivityIsUpdatedInPlace() {
        let decision = ActivityDecision.decide(live: [live("a", .showing), live("b", .pending)], plan: plan(start: nil), enabled: true, unchanged: false)
        #expect(decision == .init(endNow: ["b"], step: .update("a")))
    }

    @Test func anUnchangedPendingActivityIsLeftAlone() {
        let decision = ActivityDecision.decide(live: [live("a", .pending)], plan: plan(), enabled: true, unchanged: true)
        #expect(decision == .init(endNow: [], step: .leave(covered: true)))
    }

    /// The old activity goes only after its replacement exists: a request that fails as the app
    /// leaves the screen must not cost the day its activity.
    @Test func aChangedPendingActivityIsReplacedNotEndedFirst() {
        let decision = ActivityDecision.decide(live: [live("a", .pending)], plan: plan(count: 17), enabled: true, unchanged: false)
        #expect(decision == .init(endNow: [], step: .request(replacing: ["a"])))
    }

    /// A relaunch forgets what was applied, so it cannot know the pending activity is current.
    @Test func aForgottenPendingActivityIsReplaced() {
        let decision = ActivityDecision.decide(live: [live("a", .pending)], plan: plan(), enabled: true, unchanged: false)
        #expect(decision.step == .request(replacing: ["a"]))
    }

    @Test func twoPendingForOneDayAreBothReplaced() {
        let decision = ActivityDecision.decide(live: [live("a", .pending), live("b", .pending)], plan: plan(), enabled: true, unchanged: true)
        #expect(decision == .init(endNow: [], step: .request(replacing: ["a", "b"])))
    }

    @Test func yesterdaysLeftoverIsEnded() {
        let decision = ActivityDecision.decide(live: [live("old", .showing, day: "2026-11-23")], plan: plan(), enabled: true, unchanged: false)
        #expect(decision == .init(endNow: ["old"], step: .request(replacing: [])))
    }

    /// iOS ends an activity after eight hours but leaves its card up for hours more. That card
    /// must go, or a fresh activity would sit beside a frozen one.
    @Test func anActivityIOSEndedIsClearedAway() {
        let decision = ActivityDecision.decide(live: [live("done", .ended)], plan: plan(start: nil), enabled: true, unchanged: false)
        #expect(decision == .init(endNow: ["done"], step: .request(replacing: [])))
        #expect(ActivityDecision.decide(live: [live("done", .ended)], plan: nil, enabled: true, unchanged: false).endNow == ["done"])
    }

    /// The learner swiped today's activity away: it does not come back each time the app opens.
    @Test func aDismissedActivityStaysDismissed() {
        let decision = ActivityDecision.decide(live: [live("gone", .dismissed)], plan: plan(start: nil), enabled: true, unchanged: false)
        #expect(decision == .init(endNow: [], step: .leave(covered: true)))
    }

    @Test func activityWordsLeaveOutAnEmptyStreak() {
        #expect(GoalActivityCopy.spoken(DailyStatus(count: 12, goal: 30, isMet: false, streak: 0)) == "12 of 30 today")
        #expect(GoalActivityCopy.spoken(DailyStatus(count: 12, goal: 30, isMet: false, streak: 5)) == "12 of 30 today, 5 days")
    }
}

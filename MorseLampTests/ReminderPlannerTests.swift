import Foundation
import Testing
import MorseCore
@testable import MorseLamp

struct ReminderPlannerTests {
    private let today = DayKey("2026-11-24")!

    private func settings(on: Bool = true, minutes: Int = 1140, goal: DailyGoal = .standard) -> Settings {
        var settings = Settings()
        settings.reminderOn = on
        settings.reminderMinutes = minutes
        settings.dailyGoal = goal
        return settings
    }

    private func log(todayCount: Int, metDaysBack: [Int] = []) -> DayLog {
        var log = DayLog()
        for back in metDaysBack {
            for _ in 0..<30 { log.add(on: today.advanced(by: -back), goal: 30) }
        }
        for _ in 0..<todayCount { log.add(on: today, goal: 30) }
        return log
    }

    private func plan(
        _ log: DayLog, nowMinutes: Int = 600, settings: Settings? = nil,
        authorization: ReminderAuthorization = .authorized, activityDay: DayKey? = nil
    ) -> [ReminderRequest] {
        ReminderPlanner.plan(
            log: log, today: today, nowMinutes: nowMinutes, settings: settings ?? self.settings(),
            authorization: authorization, activityDay: activityDay
        )
    }

    @Test func offMeansNothing() {
        #expect(plan(log(todayCount: 12), settings: settings(on: false)).isEmpty)
    }

    @Test func deniedOrUndeterminedMeansNothing() {
        #expect(plan(log(todayCount: 12), authorization: .denied).isEmpty)
        #expect(plan(log(todayCount: 12), authorization: .undetermined).isEmpty)
    }

    @Test func todayIsIncludedWhileUnmetAndBeforeTheTime() {
        let first = plan(log(todayCount: 12)).first
        #expect(first == ReminderRequest(id: "goal-2026-11-24", day: today, minutes: 1140, title: "Morse Lamp", body: "18 to go today."))
    }

    @Test func todayIsSkippedOnceTheTimeHasCome() {
        #expect(plan(log(todayCount: 12), nowMinutes: 1140).first?.id == "goal-2026-11-25")
        #expect(plan(log(todayCount: 12), nowMinutes: 1139).first?.id == "goal-2026-11-24")
    }

    @Test func todayIsSkippedOnceMet() {
        #expect(plan(log(todayCount: 30)).first?.id == "goal-2026-11-25")
    }

    @Test func fourteenDaysAhead() {
        let requests = plan(log(todayCount: 12))
        #expect(requests.count == 14)
        #expect(requests.last?.id == "goal-2026-12-07")
        #expect(requests.allSatisfy { $0.minutes == 1140 && $0.title == "Morse Lamp" })
        #expect(requests.map(\.day) == (0..<14).map { today.advanced(by: $0) })
        #expect(plan(log(todayCount: 30)).count == 13)
    }

    @Test func activityDayIsSkipped() {
        let requests = plan(log(todayCount: 12), activityDay: today)
        #expect(requests.count == 13)
        #expect(requests.first?.id == "goal-2026-11-25")
        let tomorrow = plan(log(todayCount: 30), activityDay: today.advanced(by: 1))
        #expect(tomorrow.first?.id == "goal-2026-11-26")
    }

    @Test func tomorrowMentionsTheStreakOnlyWhenTodayIsMet() {
        let met = plan(log(todayCount: 30, metDaysBack: [1, 2, 3, 4]))
        #expect(met[0].body == "30 answers keep day 6 going.")
        #expect(met[1].body == "30 answers today.")
        let open = plan(log(todayCount: 12, metDaysBack: [1, 2, 3, 4]))
        #expect(open[1].body == "30 answers today.")
    }

    @Test func bodiesFollowTheGoalSize() {
        let requests = plan(log(todayCount: 12), settings: settings(goal: .long))
        #expect(requests[0].body == "48 to go today.")
        #expect(requests[1].body == "60 answers today.")
    }

    @Test func oneAnswerLeftIsStillPlainEnglish() {
        #expect(ReminderCopy.today(remaining: 1) == "1 to go today.")
        #expect(ReminderCopy.later(goal: 15, streakIfMet: nil) == "15 answers today.")
        #expect(ReminderCopy.later(goal: 15, streakIfMet: 2) == "15 answers keep day 2 going.")
    }

    @Test func scriptedRemindersGrantUnlessDenied() async {
        let fresh = ScriptedReminders(.undetermined)
        #expect(await fresh.authorization() == .undetermined)
        #expect(await fresh.requestAuthorization())
        #expect(await fresh.authorization() == .authorized)
        let denied = ScriptedReminders(.denied)
        #expect(await denied.requestAuthorization() == false)
        #expect(await denied.authorization() == .denied)
        // The silent service reports itself as refused, so a fixture launch never offers reminders.
        #expect(await NullReminders().authorization() == .denied)
        #expect(await NullReminders().requestAuthorization() == false)
    }

    /// A trigger that carries a calendar is pinned to the time zone it was made in, so a
    /// traveller would be reminded at the old zone's hour. The parts carry neither.
    @Test func fireTimeFloatsWithTheDevice() {
        let request = ReminderRequest(id: "goal-2026-11-24", day: DayKey("2026-11-24")!, minutes: 1155, title: "", body: "")
        let parts = SystemReminders.fireTime(for: request, deviceCalendar: Calendar(identifier: .gregorian))
        #expect(parts.calendar == nil)
        #expect(parts.timeZone == nil)
        #expect([parts.year, parts.month, parts.day, parts.hour, parts.minute] == [2026, 11, 24, 19, 15])
    }

    /// With no calendar on the parts, iOS reads them in the device's own: the year must be that calendar's year.
    @Test func fireTimeIsWrittenInTheDevicesCalendar() {
        let request = ReminderRequest(id: "goal-2026-11-24", day: DayKey("2026-11-24")!, minutes: 1140, title: "", body: "")
        let parts = SystemReminders.fireTime(for: request, deviceCalendar: Calendar(identifier: .buddhist))
        #expect([parts.year, parts.month, parts.day, parts.hour] == [2569, 11, 24, 19])
    }

    @Test func everyReminderIdCarriesThePrefix() {
        #expect(ReminderRequest.idPrefix == "goal-")
        #expect(plan(log(todayCount: 12)).allSatisfy { $0.id.hasPrefix(ReminderRequest.idPrefix) })
    }
}

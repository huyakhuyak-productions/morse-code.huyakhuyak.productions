import Testing
@testable import MorseLamp

struct DailyCopyTests {
    private let open = DailyStatus(count: 12, goal: 30, isMet: false, streak: 5)
    private let done = DailyStatus(count: 31, goal: 30, isMet: true, streak: 6)

    @Test func countReadsAsAFractionThenDone() {
        #expect(DailyCopy.count(open) == "12/30")
        #expect(DailyCopy.count(done) == "Done")
    }

    @Test func spokenCountNamesToday() {
        #expect(DailyCopy.spoken(open) == "12 of 30 today")
        #expect(DailyCopy.spoken(done) == "Daily goal done")
    }

    @Test func streakCountsDays() {
        #expect(DailyCopy.streak(0) == "0 days")
        #expect(DailyCopy.streak(1) == "1 day")
        #expect(DailyCopy.streak(5) == "5 days")
    }

    @Test func spokenWithStreakJoinsTheTwo() {
        #expect(DailyCopy.spokenWithStreak(open) == "12 of 30 today, 5 days")
        #expect(DailyCopy.spokenWithStreak(done) == "Daily goal done, 6 days")
    }

    @Test func aMetDayIsAlwaysAFullBar() {
        #expect(DailyStatus(count: 30, goal: 60, isMet: true, streak: 5).fraction == 1)
        #expect(DailyStatus(count: 30, goal: 60, isMet: false, streak: 5).fraction == 0.5)
        #expect(DailyStatus(count: 90, goal: 60, isMet: false, streak: 0).fraction == 1)
    }

    @Test func reminderOfferCopy() {
        #expect(ReminderOfferCopy.title == "Same time tomorrow?")
        #expect(ReminderOfferCopy.message == "One reminder a day, only while the goal is open. Change it in Settings.")
        #expect(ReminderOfferCopy.accept == "Remind me")
        #expect(ReminderOfferCopy.decline == "Not now")
    }
}

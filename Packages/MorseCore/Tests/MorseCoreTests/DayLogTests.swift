import Testing
@testable import MorseCore

@Test func dayKeyRoundTripsItsText() {
    let key = DayKey("2026-11-24")
    #expect(key == DayKey(year: 2026, month: 11, day: 24))
    #expect(key?.description == "2026-11-24")
    #expect(DayKey("2026-1-5") == nil)
}

@Test func dayKeyRejectsImpossibleDates() {
    #expect(DayKey(year: 2026, month: 2, day: 29) == nil)
    #expect(DayKey(year: 2028, month: 2, day: 29) != nil)
    #expect(DayKey(year: 2026, month: 13, day: 1) == nil)
    #expect(DayKey(year: 2026, month: 4, day: 31) == nil)
}

@Test func advancingCrossesMonthYearAndLeapDay() {
    #expect(DayKey("2026-12-31")!.advanced(by: 1) == DayKey("2027-01-01"))
    #expect(DayKey("2028-02-28")!.advanced(by: 1) == DayKey("2028-02-29"))
    #expect(DayKey("2026-03-01")!.advanced(by: -1) == DayKey("2026-02-28"))
    #expect(DayKey(ordinal: 0) == DayKey("1970-01-01"))
    #expect(DayKey("2026-11-24")! < DayKey("2026-11-25")!)
}

private let d = DayKey("2026-11-24")!

private func met(_ log: inout DayLog, _ day: DayKey, goal: Int = 3) {
    for _ in 0..<goal { log.add(on: day, goal: goal) }
}

@Test func addingMeetsTheGoalExactlyOnce() {
    var log = DayLog()
    #expect(log.add(on: d, goal: 2) == false)
    #expect(log.add(on: d, goal: 2) == true)
    #expect(log.add(on: d, goal: 2) == false)
    #expect(log.count(on: d) == 3)
    #expect(log.isMet(on: d))
    #expect(log.hasMetAnyDay)
}

@Test func anEmptyLogHasNothingMet() {
    let log = DayLog()
    #expect(log.count(on: d) == 0)
    #expect(!log.isMet(on: d))
    #expect(!log.hasMetAnyDay)
    #expect(log.streak(asOf: d) == 0)
}

@Test func streakCountsConsecutiveMetDays() {
    var log = DayLog()
    for back in 0..<5 { met(&log, d.advanced(by: -back)) }
    #expect(log.streak(asOf: d) == 5)
}

@Test func todayUnmetKeepsYesterdaysStreak() {
    var log = DayLog()
    met(&log, d.advanced(by: -2))
    met(&log, d.advanced(by: -1))
    log.add(on: d, goal: 3)
    #expect(log.streak(asOf: d) == 2)
}

@Test func aMissedDayResetsToZero() {
    var log = DayLog()
    met(&log, d.advanced(by: -3))
    met(&log, d.advanced(by: -2))
    #expect(log.streak(asOf: d) == 0)
}

@Test func raisingTheGoalNeverUnmeetsADay() {
    var log = DayLog()
    met(&log, d, goal: 15)
    log.apply(goal: 60, on: d)
    #expect(log.isMet(on: d))
    #expect(log.add(on: d, goal: 60) == false)
}

@Test func loweringTheGoalCanMeetToday() {
    var log = DayLog()
    for _ in 0..<20 { log.add(on: d, goal: 30) }
    #expect(!log.isMet(on: d))
    log.apply(goal: 15, on: d)
    #expect(log.isMet(on: d))
}

@Test func futureEntriesAreIgnoredByTheStreak() {
    var log = DayLog()
    met(&log, d)
    met(&log, d.advanced(by: 1))
    met(&log, d.advanced(by: 2))
    #expect(log.streak(asOf: d) == 1)
}

@Test func pruningKeepsSixtyDaysAndTheLiveRun() {
    var log = DayLog()
    for back in 0..<90 { met(&log, d.advanced(by: -back)) }
    met(&log, d.advanced(by: -200))
    log.prune(asOf: d)
    #expect(log.streak(asOf: d) == 90)
    #expect(log.count(on: d.advanced(by: -200)) == 0)
}

/// The window is counted back from the newest logged day, which here is today.
@Test func pruningDropsOldDaysOutsideTheRun() {
    var log = DayLog()
    log.add(on: d, goal: 3)
    met(&log, d.advanced(by: -61))
    met(&log, d.advanced(by: -59))
    log.prune(asOf: d)
    #expect(log.count(on: d.advanced(by: -61)) == 0)
    #expect(log.count(on: d.advanced(by: -59)) == 3)
}

@Test func pruningKeepsDaysDatedAfterToday() {
    var log = DayLog()
    met(&log, d.advanced(by: 3))
    log.prune(asOf: d)
    #expect(log.count(on: d.advanced(by: 3)) == 3)
}

// MARK: Review hardening

@Test func dayKeyFollowsTheCenturyLeapRules() {
    #expect(DayKey(year: 2100, month: 2, day: 29) == nil)
    #expect(DayKey(year: 1900, month: 2, day: 29) == nil)
    #expect(DayKey(year: 2000, month: 2, day: 29) != nil)
    #expect(DayKey("2100-02-28")!.advanced(by: 1) == DayKey("2100-03-01"))
    #expect(DayKey("2000-02-28")!.advanced(by: 1) == DayKey("2000-02-29"))
    #expect(DayKey(ordinal: -1) == DayKey("1969-12-31"))
}

@Test func ordinalsRoundTripAcrossFourCenturies() {
    var previous = DayKey(ordinal: -80_001)
    for ordinal in -80_000...80_000 {
        let key = DayKey(ordinal: ordinal)
        #expect(key.ordinal == ordinal)
        #expect(DayKey(year: key.year, month: key.month, day: key.day) == key)
        #expect(previous < key)
        previous = key
    }
}

@Test func pruningKeepsExactlySixtyDays() {
    var log = DayLog()
    log.add(on: d, goal: 30)
    met(&log, d.advanced(by: -59))
    met(&log, d.advanced(by: -60))
    log.prune(asOf: d)
    #expect(log.count(on: d.advanced(by: -59)) == 3)
    #expect(log.count(on: d.advanced(by: -60)) == 0)
}

@Test func pruningKeepsARunThatEndedYesterday() {
    var log = DayLog()
    for back in 1...90 { met(&log, d.advanced(by: -back)) }
    log.prune(asOf: d)
    #expect(log.streak(asOf: d) == 90)
}

/// A clock set a few days forward, pruned there, then set back: the long streak must still be whole.
@Test func pruningSurvivesAClockSetForward() {
    var log = DayLog()
    for back in 1...90 { met(&log, d.advanced(by: -back)) }
    log.prune(asOf: d.advanced(by: 3))
    #expect(log.streak(asOf: d) == 90)
}

@Test func pruningSurvivesAClockSetFarForward() {
    var log = DayLog()
    met(&log, d)
    log.prune(asOf: d.advanced(by: 400))
    #expect(log.count(on: d) == 3)
}

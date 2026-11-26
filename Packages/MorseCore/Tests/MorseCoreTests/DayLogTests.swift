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

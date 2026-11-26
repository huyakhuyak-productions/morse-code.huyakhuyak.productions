import Foundation
import Testing
import MorseCore
@testable import MorseLamp

struct WallClockTests {
    private let utc = TimeZone(identifier: "UTC")!
    private let kyiv = TimeZone(identifier: "Europe/Kyiv")!

    private func instant(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    @Test func todayFollowsTheZone() {
        let late = instant("2026-11-24T23:30:00Z")
        #expect(WallClock.fixed(late, timeZone: utc).today() == DayKey("2026-11-24"))
        #expect(WallClock.fixed(late, timeZone: kyiv).today() == DayKey("2026-11-25"))
    }

    /// 29 March 2026 is 23 hours long in Kyiv: the clocks skip from 03:00 to 04:00.
    @Test func nextMidnightSurvivesDST() {
        let clock = WallClock.fixed(instant("2026-03-28T22:30:00Z"), timeZone: kyiv)
        #expect(clock.today() == DayKey("2026-03-29"))
        #expect(clock.nextMidnight() == clock.date(DayKey("2026-03-30")!, minutes: 0))
        #expect(clock.nextMidnight().timeIntervalSince(clock.now()) == 22.5 * 3600)
    }

    @Test func dateAndMinutesRoundTrip() {
        let clock = WallClock.fixed(instant("2026-11-24T10:00:00Z"), timeZone: kyiv)
        #expect(clock.minutesIntoDay() == 12 * 60)
        let reminder = clock.date(clock.today(), minutes: 1140)
        let then = WallClock.fixed(reminder, timeZone: kyiv)
        #expect(then.minutesIntoDay() == 1140)
        #expect(then.today() == clock.today())
    }

    @Test func runningClockKeepsMoving() async throws {
        let clock = WallClock.running(from: instant("2026-11-24T10:00:00Z"), timeZone: utc)
        let first = clock.now()
        try await Task.sleep(for: .milliseconds(20))
        #expect(clock.now() > first)
        #expect(first.timeIntervalSince(instant("2026-11-24T10:00:00Z")) < 5)
    }

    /// In Santiago the clocks skip from 24:00 to 01:00 on 6 September 2026, so that day has no midnight.
    @Test func nextMidnightExistsWhenMidnightDoesNot() {
        let santiago = TimeZone(identifier: "America/Santiago")!
        let clock = WallClock.fixed(instant("2026-09-06T03:30:00Z"), timeZone: santiago)
        #expect(clock.today() == DayKey("2026-09-05"))
        let next = clock.nextMidnight()
        #expect(next > clock.now())
        #expect(next.timeIntervalSince(clock.now()) <= 3600)
        #expect(WallClock.fixed(next, timeZone: santiago).today() == DayKey("2026-09-06"))
    }
}

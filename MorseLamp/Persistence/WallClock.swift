import Foundation
import MorseCore

/// The wall clock and time zone, as values the tests can replace. Turns an instant into the
/// day the learner would call "today" and back.
nonisolated struct WallClock: Sendable {
    var now: @Sendable () -> Date
    var timeZone: @Sendable () -> TimeZone

    /// Always Gregorian, whatever calendar the device shows, so a day key means one thing.
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone()
        return calendar
    }

    func today() -> DayKey {
        let parts = calendar.dateComponents([.year, .month, .day], from: now())
        return DayKey(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1) ?? DayKey(ordinal: 0)
    }

    func minutesIntoDay() -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: now())
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    /// The instant `minutes` after local midnight on `day`.
    func date(_ day: DayKey, minutes: Int) -> Date {
        let parts = DateComponents(year: day.year, month: day.month, day: day.day, hour: minutes / 60, minute: minutes % 60)
        return calendar.date(from: parts) ?? now()
    }

    /// The start of tomorrow. Asked of the calendar, not built from "00:00": on a day whose
    /// midnight is skipped by a clock change, the day starts at the first instant that exists.
    func nextMidnight() -> Date {
        let calendar = calendar
        let startOfToday = calendar.startOfDay(for: now())
        return calendar.date(byAdding: .day, value: 1, to: startOfToday).map { calendar.startOfDay(for: $0) }
            ?? now().addingTimeInterval(3600)
    }

    static let system = WallClock(now: { .now }, timeZone: { .autoupdatingCurrent })

    static func fixed(_ date: Date, timeZone: TimeZone) -> WallClock {
        WallClock(now: { date }, timeZone: { timeZone })
    }

    /// Starts at `date` and keeps running, so a UI test launched just before midnight can cross it.
    static func running(from date: Date, timeZone: TimeZone) -> WallClock {
        let started = Date.now
        return WallClock(now: { date.addingTimeInterval(Date.now.timeIntervalSince(started)) }, timeZone: { timeZone })
    }
}

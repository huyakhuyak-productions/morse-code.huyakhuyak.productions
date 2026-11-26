/// A calendar day in the proleptic Gregorian calendar, with no time zone attached.
/// The app decides which day an instant belongs to; everything here is integer arithmetic.
public struct DayKey: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    /// Nil for a date that does not exist, such as 31 April or 29 February in a common year.
    public init?(year: Int, month: Int, day: Int) {
        guard (1...12).contains(month), day >= 1, day <= Self.length(ofMonth: month, year: year) else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    /// Reads the zero-padded form `2026-11-24` and nothing else.
    public init?(_ text: String) {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              parts.allSatisfy({ $0.allSatisfy { ("0"..."9").contains($0) } }),
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
        else { return nil }
        self.init(year: year, month: month, day: day)
    }

    /// The day `ordinal` civil days after 1970-01-01.
    public init(ordinal: Int) {
        let shifted = ordinal + 719_468
        let era = (shifted >= 0 ? shifted : shifted - 146_096) / 146_097
        let dayOfEra = shifted - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let shiftedMonth = (5 * dayOfYear + 2) / 153
        day = dayOfYear - (153 * shiftedMonth + 2) / 5 + 1
        month = shiftedMonth < 10 ? shiftedMonth + 3 : shiftedMonth - 9
        year = yearOfEra + era * 400 + (month <= 2 ? 1 : 0)
    }

    /// Civil days since 1970-01-01. Consecutive days differ by exactly one.
    public var ordinal: Int {
        // The year is counted from March, so the leap day falls at its end.
        let shiftedYear = month <= 2 ? year - 1 : year
        let era = (shiftedYear >= 0 ? shiftedYear : shiftedYear - 399) / 400
        let yearOfEra = shiftedYear - era * 400
        let dayOfYear = (153 * (month > 2 ? month - 3 : month + 9) + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }

    public func advanced(by days: Int) -> DayKey {
        DayKey(ordinal: ordinal + days)
    }

    public var description: String {
        let y = String(year), m = String(month), d = String(day)
        return String(repeating: "0", count: max(0, 4 - y.count)) + y
            + "-" + (m.count < 2 ? "0" : "") + m
            + "-" + (d.count < 2 ? "0" : "") + d
    }

    public static func < (lhs: DayKey, rhs: DayKey) -> Bool {
        lhs.ordinal < rhs.ordinal
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let key = DayKey(text) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Expected a day like 2026-11-24, got \(text.debugDescription)")
        }
        self = key
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }

    private static func length(ofMonth month: Int, year: Int) -> Int {
        switch month {
        case 2: (year % 4 == 0 && year % 100 != 0) || year % 400 == 0 ? 29 : 28
        case 4, 6, 9, 11: 30
        default: 31
        }
    }
}

/// How many correct answers make a day count. The raw value is the number.
public enum DailyGoal: Int, Codable, CaseIterable, Sendable {
    case short = 15
    case standard = 30
    case long = 60
}

/// Correct answers per day, and whether each day reached the goal that was set at the time.
public struct DayLog: Equatable, Sendable {
    struct Entry: Equatable, Sendable {
        var count = 0
        /// Sticky: once a day is met, a later change of goal never takes it back.
        var met = false
    }

    private(set) var days: [DayKey: Entry] = [:]

    public init() {}

    public func count(on day: DayKey) -> Int {
        days[day]?.count ?? 0
    }

    public func isMet(on day: DayKey) -> Bool {
        days[day]?.met ?? false
    }

    public var hasMetAnyDay: Bool {
        days.values.contains(where: \.met)
    }

    /// Adds one answer. True only on the answer that first meets the goal that day.
    @discardableResult
    public mutating func add(on day: DayKey, goal: Int) -> Bool {
        var entry = days[day] ?? Entry()
        entry.count += 1
        let meetsNow = !entry.met && entry.count >= goal
        if meetsNow { entry.met = true }
        days[day] = entry
        return meetsNow
    }

    /// Marks `day` met if its count already reaches `goal`. Never un-meets.
    public mutating func apply(goal: Int, on day: DayKey) {
        guard var entry = days[day], !entry.met, entry.count >= goal else { return }
        entry.met = true
        days[day] = entry
    }

    /// Consecutive met days ending today, or ending yesterday while today is still open.
    /// Days dated after `today` never count.
    public func streak(asOf today: DayKey) -> Int {
        var day = isMet(on: today) ? today : today.advanced(by: -1)
        var length = 0
        while isMet(on: day) {
            length += 1
            day = day.advanced(by: -1)
        }
        return length
    }
}

extension DayLog {
    /// Days older than this are forgotten unless the current streak still runs through them.
    public static let retainedDays = 60

    /// Drops days the app no longer needs. The window is measured from the newest day logged
    /// up to `today`, not from `today` itself: a clock that jumps forward and comes back must not
    /// cost a long streak, and days dated after `today` stay for the same reason. The price is
    /// that a run the learner has abandoned lingers until the next answer.
    public mutating func prune(asOf today: DayKey) {
        guard let anchor = days.keys.filter({ $0 <= today }).max() else { return }
        let runStart = anchor.ordinal - streak(asOf: anchor)
        let oldestKept = min(anchor.ordinal - Self.retainedDays + 1, runStart)
        days = days.filter { $0.key.ordinal >= oldestKept }
    }
}

extension DayLog: Codable {
    static let formatVersion = 1

    private enum CodingKeys: String, CodingKey { case version, days }

    /// Reads what it can. A day with a bad key or a bad value is dropped, a negative count
    /// becomes zero, and a missing or unreadable `days` gives an empty log.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let stored = (try? container.decodeIfPresent([String: LossyEntry].self, forKey: .days)) ?? [:]
        for (text, lossy) in stored {
            guard let key = DayKey(text), let entry = lossy.entry, entry.count > 0 || entry.met else { continue }
            days[key] = entry
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(Self.formatVersion, forKey: .version)
        let stored = Dictionary(uniqueKeysWithValues: days.map { ($0.key.description, StoredEntry(count: $0.value.count, met: $0.value.met)) })
        try container.encode(stored, forKey: .days)
    }

    private struct StoredEntry: Codable {
        var count: Int?
        var met: Bool?
    }

    /// Never throws, so one unreadable day cannot fail the dictionary it sits in.
    private struct LossyEntry: Decodable {
        /// Far beyond any real day, and far enough from the integer limit that adding to it is safe.
        static let largestCount = 1_000_000

        let entry: Entry?

        init(from decoder: any Decoder) {
            guard let stored = try? StoredEntry(from: decoder) else {
                entry = nil
                return
            }
            entry = Entry(count: min(Self.largestCount, max(0, stored.count ?? 0)), met: stored.met ?? false)
        }
    }
}

import Foundation
import MorseCore

/// Launch arguments for screenshots, audits and tests. All optional; a plain launch changes nothing.
nonisolated struct LaunchConfiguration: Equatable {
    /// Throw away saved state and start fresh.
    var resetState = false
    /// Start from a named `fixtures` entry instead of saved state.
    var fixture: String? = nil
    /// Seed the character picker for repeatable drills.
    var rngSeed: UInt64? = nil
    /// Drive the lamp without the audio engine.
    var silentAudio = false
    /// Open straight on a screen: "home" (the default), "keying", "listening", "settings", "controls" (the control gallery).
    var screen: String? = nil
    /// Force the first drill prompt.
    var firstTarget: Character? = nil
    /// Pretend the wall clock read this when the app launched; it keeps running from there.
    var now: Date? = nil
    /// Answer notification permission from a script instead of the system: "undetermined", "authorized" or "denied".
    var reminders: ReminderAuthorization? = nil
}

nonisolated extension LaunchConfiguration {
    /// `["MorseLamp", "--fixture", "tenUnlocked", "--rng-seed", "42", "--silent-audio"]`.
    init(arguments: [String]) {
        self.init()
        var iterator = arguments.dropFirst().makeIterator()
        while let argument = iterator.next() {
            switch argument {
            case "--reset-state": resetState = true
            case "--silent-audio": silentAudio = true
            case "--fixture": fixture = iterator.next()
            case "--rng-seed": rngSeed = iterator.next().flatMap { UInt64($0) }
            case "--screen": screen = iterator.next()
            case "--first-target": firstTarget = iterator.next().flatMap { $0.count == 1 ? $0.first : nil }
            case "--now": now = iterator.next().flatMap(Self.localTime)
            case "--reminders": reminders = iterator.next().flatMap { ReminderAuthorization(rawValue: $0) }
            default: continue
            }
        }
    }

    /// `2026-11-24T18:59:30`, read in the device's own time zone.
    private static func localTime(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return formatter.date(from: text)
    }

    /// Named starting states. Each is built for the day the app believes it is, so a fixture
    /// with a streak is always a streak that ends today.
    static let fixtures: [String: @Sendable (DayKey) -> AppState] = [
        "fresh": { _ in AppState() },
        "aboutToUnlock": { _ in
            var state = practised(solidKM(skippingLastMKeying: true))
            state.estimator = DitEstimator(dit: 0.12)
            return state
        },
        "tenUnlocked": { _ in tenUnlocked() },
        "listeningBehind": { _ in
            var progress = LearnerProgress.initial
            let rule = UnlockPace.standard.rule
            for _ in 0..<18 {
                progress.log("K", .keying, correct: true, rule: rule)
                progress.log("M", .keying, correct: true, rule: rule)
            }
            var state = practised(progress)
            state.hasListened = false
            return state
        },
        "complete": { _ in
            var state = practised(solidKM(skippingLastMKeying: false))
            for _ in 0..<34 { state.progress.unlockNext() }
            return state
        },
        // Ten letters, a four-day streak, and one answer short of today's goal of 30.
        "goalAlmostMet": { today in
            var state = tenUnlocked()
            state.days = history(endingAt: today, metDaysBack: [1, 2, 3, 4], todayCount: 29)
            return state
        },
        // Ten letters and a five-day streak that includes today.
        "goalMet": { today in
            var state = tenUnlocked()
            state.days = history(endingAt: today, metDaysBack: [1, 2, 3, 4], todayCount: 30)
            return state
        },
        // Ten letters and a streak that ended the day before yesterday.
        "streakBroken": { today in
            var state = tenUnlocked()
            state.days = history(endingAt: today, metDaysBack: [2, 3, 4], todayCount: 0)
            return state
        },
    ]

    private static func tenUnlocked() -> AppState {
        var state = practised(solidKM(skippingLastMKeying: false))
        for _ in 0..<8 { state.progress.unlockNext() }
        return state
    }

    /// A day log at the standard goal: the listed days before `today` met, and `todayCount` answers today.
    private static func history(endingAt today: DayKey, metDaysBack: [Int], todayCount: Int) -> DayLog {
        let goal = DailyGoal.standard.rawValue
        var log = DayLog()
        for back in metDaysBack {
            for _ in 0..<goal { log.add(on: today.advanced(by: -back), goal: goal) }
        }
        for _ in 0..<todayCount { log.add(on: today, goal: goal) }
        return log
    }

    /// K and M with the Standard newest-letter floor of correct attempts in each skill. With the
    /// flag, M keying stops one short, so one more correct M keying makes the set solid at Standard.
    private static func solidKM(skippingLastMKeying: Bool) -> LearnerProgress {
        var progress = LearnerProgress.initial
        let rule = UnlockPace.standard.rule
        for round in 0..<rule.newestFloor {
            for skill in Skill.allCases {
                progress.log("K", skill, correct: true, rule: rule)
                if skippingLastMKeying && skill == .keying && round == rule.newestFloor - 1 { continue }
                progress.log("M", skill, correct: true, rule: rule)
            }
        }
        return progress
    }

    private static func practised(_ progress: LearnerProgress) -> AppState {
        var state = AppState()
        state.progress = progress
        state.settings.pace = .standard
        state.hasKeyed = true
        state.hasListened = true
        return state
    }
}

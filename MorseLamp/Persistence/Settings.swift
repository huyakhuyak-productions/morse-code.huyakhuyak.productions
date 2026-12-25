import MorseCore
import SwiftUI

/// How the listening drill asks for the answer.
nonisolated enum AnswerMode: String, Codable, CaseIterable, Sendable {
    /// Choices until ten characters are unlocked, then the keyboard.
    case automatic
    case choices
    case keyboard
}

nonisolated enum Theme: String, Codable, CaseIterable, Sendable {
    case system, dark, light

    /// Nil follows the system.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .dark: .dark
        case .light: .light
        }
    }
}

/// Everything the Settings screen edits. Defaults are the spec's.
nonisolated struct Settings: Codable, Equatable, Sendable {
    var strictTiming = false
    var answerMode = AnswerMode.automatic
    /// Playback speed, PARIS words per minute.
    var wpm = 15
    var pitchHz = 600.0
    var haptics = true
    var theme = Theme.system
    /// Show each letter's code in the grid and the letter sheet. Off is the Koch default: hear a
    /// letter before you see it.
    var showsCodes = false
    var keyPosition = KeyPosition.bottom
    var showsPreviousLetter = false
    /// How quickly new characters unlock.
    var pace = UnlockPace.relaxed
    private let movedFromStandardToRelaxedPace = true
    /// Correct answers that make a day count.
    var dailyGoal = DailyGoal.standard
    /// The learner wants a reminder. Whether iOS allows one is asked each time, never stored.
    var reminderOn = false
    /// Minutes after local midnight; 19:00 by default.
    var reminderMinutes = 19 * 60

    init() {}

    /// Every field is optional on the way in, so a file from an older build still loads.
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        strictTiming = try c.decodeIfPresent(Bool.self, forKey: .strictTiming) ?? strictTiming
        answerMode = try c.decodeIfPresent(AnswerMode.self, forKey: .answerMode) ?? answerMode
        wpm = try c.decodeIfPresent(Int.self, forKey: .wpm) ?? wpm
        pitchHz = try c.decodeIfPresent(Double.self, forKey: .pitchHz) ?? pitchHz
        haptics = try c.decodeIfPresent(Bool.self, forKey: .haptics) ?? haptics
        theme = try c.decodeIfPresent(Theme.self, forKey: .theme) ?? theme
        showsCodes = try c.decodeIfPresent(Bool.self, forKey: .showsCodes) ?? showsCodes
        keyPosition = (try? c.decodeIfPresent(KeyPosition.self, forKey: .keyPosition)) ?? keyPosition
        showsPreviousLetter = (try? c.decodeIfPresent(Bool.self, forKey: .showsPreviousLetter)) ?? showsPreviousLetter
        // An unknown value from a newer build falls back instead of failing the whole file.
        pace = (try? c.decodeIfPresent(UnlockPace.self, forKey: .pace)) ?? pace
        let savedBeforeRelaxedBecameTheDefault = !c.contains(.movedFromStandardToRelaxedPace)
        if savedBeforeRelaxedBecameTheDefault, pace == .standard { pace = .relaxed }
        dailyGoal = (try? c.decodeIfPresent(DailyGoal.self, forKey: .dailyGoal)) ?? dailyGoal
        // The reminder fields are conveniences: one of the wrong type falls back to its default.
        reminderOn = (try? c.decodeIfPresent(Bool.self, forKey: .reminderOn)) ?? reminderOn
        reminderMinutes = min(1439, max(0, (try? c.decodeIfPresent(Int.self, forKey: .reminderMinutes)) ?? reminderMinutes))
    }

    private enum CodingKeys: String, CodingKey {
        case strictTiming, keyPosition, showsPreviousLetter, answerMode, wpm, pitchHz, haptics, theme, pace, movedFromStandardToRelaxedPace, dailyGoal, reminderOn, reminderMinutes
        /// The switch once governed locked letters only; the key stays so saved files still apply.
        case showsCodes = "codesOnLocked"
    }
}

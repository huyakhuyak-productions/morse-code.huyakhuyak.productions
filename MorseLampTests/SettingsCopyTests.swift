import Foundation
import Testing
import MorseCore
@testable import MorseLamp

struct SettingsCopyTests {
    @Test func answerModeExplanations() {
        #expect(SettingsCopy.answerModeExplanation(.automatic) == "Choices until 10 letters are unlocked, then the keyboard.")
        #expect(SettingsCopy.answerModeExplanation(.choices) == "A few candidates every time.")
        #expect(SettingsCopy.answerModeExplanation(.keyboard) == "The full grid every time.")
    }

    @Test func showsCodesExplanation() {
        #expect(SettingsCopy.showsCodesExplanation == "Off is how Morse is taught: hear a letter before you see it.")
    }

    @Test func previousLetterCopy() {
        #expect(SettingsCopy.previousLetterExplanation == "Above the letter to key, the letter that is one dot or dash shorter: W above P.")
        #expect(KeyingCopy.previousLetter("W") == "Previous letter W")
    }

    @Test func keyPositionCopy() {
        #expect(KeyPosition.allCases.map(SettingsCopy.keyPositionLabel) == ["Bottom", "Raised", "High"])
        #expect(SettingsCopy.keyPositionExplanation(.bottom) == "The key sits at the bottom edge of the screen.")
        #expect(SettingsCopy.keyPositionExplanation(.raised) == "The key sits a fifth of the way up the screen.")
        #expect(SettingsCopy.keyPositionExplanation(.high) == "The key sits a third of the way up, where a thumb rests.")
    }

    @Test func paceCopy() {
        #expect(UnlockPace.allCases.map(SettingsCopy.paceLabel) == ["Relaxed", "Standard", "Strict"])
        #expect(SettingsCopy.paceExplanation(.relaxed) == "New letters come quickly. Expect to revisit some.")
        #expect(SettingsCopy.paceExplanation(.standard) == "The Koch 90% rule, trimmed for one tap at a time.")
        #expect(SettingsCopy.paceExplanation(.strict) == "Each letter seasons for 20 rounds in both skills first.")
    }

    @Test func resetCopy() {
        #expect(SettingsCopy.resetTitle == "Reset all progress?")
        #expect(SettingsCopy.resetMessage == "This locks everything except K and M and clears your streak.")
    }

    @Test func goalCopy() {
        #expect(DailyGoal.allCases.map(SettingsCopy.goalLabel) == ["15", "30", "60"])
        #expect(SettingsCopy.goalExplanation == "Correct answers a day, in either drill.")
    }

    @Test func reminderCopy() {
        #expect(SettingsCopy.reminderExplanation == "One notification a day, only while the goal is open.")
        #expect(SettingsCopy.reminderDenied == "Notifications are off for Morse Lamp in iOS Settings.")
        let british = Locale(identifier: "en_GB")
        #expect(SettingsCopy.reminderTime(1140, locale: british) == "19:00")
        #expect(SettingsCopy.reminderTime(375, locale: british) == "6:15")
    }
}

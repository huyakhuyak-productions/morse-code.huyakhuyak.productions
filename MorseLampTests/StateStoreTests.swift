import Foundation
import Testing
import MorseCore
@testable import MorseLamp

struct StateStoreTests {
    @Test func paceDefaultsToRelaxedAndSurvivesUnknownValues() throws {
        #expect(Settings().pace == .relaxed)
        let json = Data(#"{"settings":{"pace":"turbo","wpm":22}}"#.utf8)
        let state = try JSONDecoder().decode(AppState.self, from: json)
        #expect(state.settings.pace == .relaxed)
        #expect(state.settings.wpm == 22)
        let strict = Data(#"{"settings":{"pace":"strict"}}"#.utf8)
        #expect(try JSONDecoder().decode(AppState.self, from: strict).settings.pace == .strict)
    }

    @Test func standardSavedBeforeRelaxedBecameTheDefaultMovesToRelaxedOnce() throws {
        let savedByAnEarlierBuild = Data(#"{"settings":{"pace":"standard","wpm":22}}"#.utf8)
        var settings = try JSONDecoder().decode(AppState.self, from: savedByAnEarlierBuild).settings
        #expect(settings.pace == .relaxed)
        #expect(settings.wpm == 22)

        settings.pace = .standard
        let savedAfterTheLearnerChoseStandardAgain = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(Settings.self, from: savedAfterTheLearnerChoseStandardAgain).pace == .standard)
    }

    @Test(arguments: [UnlockPace.relaxed, .strict])
    func otherPacesSavedBeforeRelaxedBecameTheDefaultStay(pace: UnlockPace) throws {
        let savedByAnEarlierBuild = Data(#"{"settings":{"pace":"\#(pace.rawValue)"}}"#.utf8)
        #expect(try JSONDecoder().decode(AppState.self, from: savedByAnEarlierBuild).settings.pace == pace)
    }

    @Test func aNewInstallKeepsStandardOnceChosen() throws {
        var settings = Settings()
        settings.pace = .standard
        let saved = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(Settings.self, from: saved).pace == .standard)
    }

    /// Unreadable nudges or guided rounds are dropped without failing the rest of the file.
    @Test func unreadableNudgesAndGuidedRoundsAreDropped() throws {
        let nudges = Data(#"{"nudges":[{"drill":"humming","character":"M"}],"settings":{"wpm":22}}"#.utf8)
        let state = try JSONDecoder().decode(AppState.self, from: nudges)
        #expect(state.nudges.isEmpty)
        #expect(state.settings.wpm == 22)
        let guided = Data(#"{"guided":{"drill":"keying","character":"MM","remaining":3}}"#.utf8)
        #expect(try JSONDecoder().decode(AppState.self, from: guided).guided == nil)
    }

    @Test func fileStoreRoundTrips() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).json")
        let store = FileStateStore(url: url)
        #expect(try store.load() == nil)
        var s = AppState()
        s.settings.wpm = 22
        s.progress.log("K", .keying, correct: true, rule: UnlockPace.standard.rule)
        try store.save(s)
        #expect(try store.load() == s)
    }

    /// A field added in a later build must not make an older file undecodable.
    @Test func decodesStateWithMissingKeys() throws {
        let json = Data(#"{"settings":{"wpm":22},"hasKeyed":true}"#.utf8)
        let state = try JSONDecoder().decode(AppState.self, from: json)
        #expect(state.settings.wpm == 22)
        #expect(state.settings.pitchHz == 600)
        #expect(state.hasKeyed)
        #expect(state.progress == .initial)
        #expect(state.estimator == DitEstimator())
        #expect(state.nudges.isEmpty)
    }

    @Test func nudgesRoundTrip() throws {
        var state = AppState()
        state.nudges = [Nudge(drill: .keying, character: "M")]
        let decoded = try JSONDecoder().decode(AppState.self, from: JSONEncoder().encode(state))
        #expect(decoded == state)
    }

    /// An unreadable file is set aside, never silently overwritten by the next save.
    @Test func unreadableFileIsMovedAside() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appending(path: "state.json")
        try Data("not json".utf8).write(to: url)
        let store = FileStateStore(url: url)
        #expect(throws: (any Error).self) { try store.load() }
        #expect(!FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))
        let siblings = try FileManager.default.contentsOfDirectory(atPath: dir.path(percentEncoded: false))
        #expect(siblings.contains { $0.hasPrefix("state") && $0.contains("unreadable") })
    }

    @Test func settingsDefaultsMatchSpec() {
        let s = Settings()
        #expect(!s.strictTiming)
        #expect(s.answerMode == .automatic)
        #expect(s.wpm == 15)
        #expect(s.pitchHz == 600)
        #expect(s.haptics)
        #expect(s.theme == .system)
        #expect(!s.showsCodes)
    }

    /// The codes switch kept its original storage key when it was renamed, so a saved file still applies.
    @Test func showsCodesReadsTheOriginalKey() throws {
        let json = Data(#"{"settings":{"codesOnLocked":true}}"#.utf8)
        #expect(try JSONDecoder().decode(AppState.self, from: json).settings.showsCodes)
        var settings = Settings()
        settings.showsCodes = true
        let encoded = try String(decoding: JSONEncoder().encode(settings), as: UTF8.self)
        #expect(encoded.contains(#""codesOnLocked":true"#))
    }

    @Test func previousLetterIsOffUntilSwitchedOnAndSurvivesASave() throws {
        #expect(!Settings().showsPreviousLetter)
        let older = Data(#"{"settings":{"wpm":22}}"#.utf8)
        #expect(try !JSONDecoder().decode(AppState.self, from: older).settings.showsPreviousLetter)
        var settings = Settings()
        settings.showsPreviousLetter = true
        let saved = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(Settings.self, from: saved).showsPreviousLetter)
    }

    @Test func previousLetterOfTheWrongTypeFallsBackToOffAndKeepsTheRest() throws {
        let json = Data(#"{"settings":{"showsPreviousLetter":"yes","wpm":22}}"#.utf8)
        let settings = try JSONDecoder().decode(AppState.self, from: json).settings
        #expect(!settings.showsPreviousLetter)
        #expect(settings.wpm == 22)
    }

    @Test func keyPositionIsBottomUntilChangedAndSurvivesASave() throws {
        #expect(Settings().keyPosition == .bottom)
        let older = Data(#"{"settings":{"wpm":22}}"#.utf8)
        #expect(try JSONDecoder().decode(AppState.self, from: older).settings.keyPosition == .bottom)
        var settings = Settings()
        settings.keyPosition = .high
        let saved = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(Settings.self, from: saved).keyPosition == .high)
    }

    @Test func unknownKeyPositionFallsBackToBottomAndKeepsTheRest() throws {
        let json = Data(#"{"settings":{"keyPosition":"floating","wpm":22}}"#.utf8)
        let settings = try JSONDecoder().decode(AppState.self, from: json).settings
        #expect(settings.keyPosition == .bottom)
        #expect(settings.wpm == 22)
    }

    @Test func launchConfigurationParses() {
        let c = LaunchConfiguration(arguments: ["MorseLamp", "--fixture", "tenUnlocked", "--rng-seed", "42", "--silent-audio"])
        #expect(c == LaunchConfiguration(resetState: false, fixture: "tenUnlocked", rngSeed: 42, silentAudio: true))
    }

    @Test func olderFileLoadsWithAnEmptyDayLog() throws {
        let json = Data(#"{"settings":{"wpm":22},"hasKeyed":true}"#.utf8)
        let state = try JSONDecoder().decode(AppState.self, from: json)
        #expect(state.days == DayLog())
        #expect(state.settings.dailyGoal == .standard)
        #expect(state.settings.reminderOn == false)
        #expect(state.settings.reminderMinutes == 1140)
        #expect(state.reminderAsked == false)
    }

    @Test func unreadableDayLogKeepsProgress() throws {
        let json = Data(#"{"days":7,"settings":{"wpm":22,"dailyGoal":45},"hasKeyed":true}"#.utf8)
        let state = try JSONDecoder().decode(AppState.self, from: json)
        #expect(state.days == DayLog())
        #expect(state.settings.wpm == 22)
        #expect(state.settings.dailyGoal == .standard)
        #expect(state.hasKeyed)
    }

    @Test func reminderMinutesAreClamped() throws {
        let high = Data(#"{"settings":{"reminderMinutes":5000}}"#.utf8)
        #expect(try JSONDecoder().decode(AppState.self, from: high).settings.reminderMinutes == 1439)
        let low = Data(#"{"settings":{"reminderMinutes":-3}}"#.utf8)
        #expect(try JSONDecoder().decode(AppState.self, from: low).settings.reminderMinutes == 0)
    }

    @Test func dayLogAndGoalSurviveASave() throws {
        var state = AppState()
        state.days.add(on: DayKey("2026-11-24")!, goal: 30)
        state.settings.dailyGoal = .long
        state.settings.reminderOn = true
        state.settings.reminderMinutes = 480
        state.reminderAsked = true
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(AppState.self, from: data) == state)
    }

    /// A reminder field of the wrong type costs that field, never the learner's progress.
    @Test func wrongTypedReminderFieldsKeepProgress() throws {
        let json = Data(#"{"settings":{"wpm":22,"reminderMinutes":"19:00","reminderOn":1},"reminderAsked":"yes","hasKeyed":true}"#.utf8)
        let state = try JSONDecoder().decode(AppState.self, from: json)
        #expect(state.settings.wpm == 22)
        #expect(state.settings.reminderMinutes == 1140)
        #expect(state.settings.reminderOn == false)
        #expect(state.reminderAsked == false)
        #expect(state.hasKeyed)
    }
}

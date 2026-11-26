import Foundation
import Testing
import MorseCore
@testable import MorseLamp

@MainActor
struct AppModelTests {
    @Test func automaticAnswerModeSwitchesAtTen() {
        let m = AppModel(store: MemoryStateStore(), launch: .init(arguments: []))
        #expect(m.resolvedAnswerMode() == .choices)
        m.state = LaunchConfiguration.fixtures["tenUnlocked"]!()
        #expect(m.resolvedAnswerMode() == .keyboard)
        m.state.settings.answerMode = .choices
        #expect(m.resolvedAnswerMode() == .choices)
    }

    @Test func resetClearsEverythingButKAndM() {
        let store = MemoryStateStore()
        let m = AppModel(store: store, launch: .init(arguments: ["MorseLamp", "--fixture", "tenUnlocked"]))
        m.state.estimator = DitEstimator(dit: 0.2)
        m.resetProgress()
        #expect(m.state.progress == .initial)
        #expect(m.state.estimator == DitEstimator())
        #expect(m.state.guided == nil)
        // The first-run hints come back too; only settings survive a reset.
        #expect(!m.state.hasKeyed)
        #expect(!m.state.hasListened)
        #expect(m.state.settings.answerMode == .automatic)
        #expect(store.saved.last == m.state)
    }

    @Test func aboutToUnlockFixtureUnlocksOnOneMoreKeying() {
        var s = LaunchConfiguration.fixtures["aboutToUnlock"]!()
        #expect(!s.progress.isSetSolid(UnlockPace.standard.rule))
        s.progress.log("M", .keying, correct: true, rule: UnlockPace.standard.rule)
        #expect(s.progress.pendingUnlock)
        #expect(AppModel(store: MemoryStateStore(), launch: .init(arguments: [])).rule == UnlockPace.standard.rule)
    }

    @Test func listeningBehindFixtureIsSixtyPercentThere() {
        let s = LaunchConfiguration.fixtures["listeningBehind"]!()
        #expect(UnlockOutlook(progress: s.progress, rule: UnlockPace.standard.rule).percent == 60)
        #expect(!s.hasListened)
    }

    @Test func nudgeIsRecordedOncePerDrillAndLetter() {
        let m = AppModel(store: MemoryStateStore(), launch: .init(arguments: ["MorseLamp", "--fixture", "listeningBehind"]))
        #expect(m.isNudgeDue(in: .keying))
        #expect(m.state.nudges.isEmpty)  // checking has no side effects
        m.recordNudge(in: .keying)
        #expect(m.state.nudges == [Nudge(drill: .keying, character: "M")])
        #expect(!m.isNudgeDue(in: .keying))
        #expect(!m.isNudgeDue(in: .listening))
        m.resetProgress()
        #expect(m.state.nudges.isEmpty)
    }

    @Test func loggingSubsystemIsTheBundleIdentifier() {
        #expect(LampLog.subsystem == Bundle.main.bundleIdentifier)
    }

    @Test func loadingASolidSaveFlagsTheUnlock() throws {
        // A build-2 learner: 12 correct K and M in both skills is solid under standard but not strict,
        // and the reveal never fired because the file was saved before pendingUnlock existed in this shape.
        var saved = LaunchConfiguration.fixtures["fresh"]!()
        for _ in 0..<12 {
            for s in Skill.allCases {
                saved.progress.log("K", s, correct: true, rule: UnlockPace.strict.rule)
                saved.progress.log("M", s, correct: true, rule: UnlockPace.strict.rule)
            }
        }
        #expect(!saved.progress.pendingUnlock)             // 12 < 20 under strict
        let store = MemoryStateStore()
        try store.save(saved)
        let m = AppModel(store: store, launch: .init(arguments: []))
        #expect(m.state.progress.pendingUnlock)             // solid under standard
    }

    @Test func refreshNeverClearsPending() {
        let m = AppModel(store: MemoryStateStore(), launch: .init(arguments: ["MorseLamp", "--fixture", "aboutToUnlock"]))
        m.state.progress.log("M", .keying, correct: true, rule: m.rule)
        #expect(m.state.progress.pendingUnlock)
        m.state.settings.pace = .strict
        m.refreshUnlock()
        #expect(m.state.progress.pendingUnlock)
        #expect(m.state.progress.unlockedCount == 2)
    }

    // MARK: Daily goal

    private static let kyiv = TimeZone(identifier: "Europe/Kyiv")!

    /// Noon on 24 November 2026 in Kyiv.
    private static let noon = ISO8601DateFormatter().date(from: "2026-11-24T10:00:00Z")!

    private func makeApp(fixture: String, clock: WallClock? = nil) -> AppModel {
        AppModel(
            store: MemoryStateStore(),
            launch: .init(arguments: ["MorseLamp", "--fixture", fixture]),
            clock: clock ?? .fixed(Self.noon, timeZone: Self.kyiv)
        )
    }

    @Test func correctAnswerCountsTowardToday() {
        let m = makeApp(fixture: "tenUnlocked")
        #expect(m.daily == DailyStatus(count: 0, goal: 30, isMet: false, streak: 0))
        m.record("K", .keying, correct: true)
        #expect(m.daily == DailyStatus(count: 1, goal: 30, isMet: false, streak: 0))
        #expect(m.state.days.count(on: DayKey("2026-11-24")!) == 1)
        #expect(m.state.progress.record("K", .keying).total == UnlockPace.standard.rule.newestFloor + 1)
    }

    @Test func missDoesNotCount() {
        let m = makeApp(fixture: "tenUnlocked")
        let before = m.state.progress.record("K", .keying).total
        m.record("K", .keying, correct: false)
        #expect(m.daily.count == 0)
        #expect(m.state.progress.record("K", .keying).total == before + 1)
    }

    @Test func lockedCharacterDoesNotCount() {
        let m = makeApp(fixture: "fresh")
        m.record("Z", .listening, correct: true)
        #expect(m.daily.count == 0)
    }

    @Test func bothDrillsFillTheSameDay() {
        let m = makeApp(fixture: "tenUnlocked")
        m.record("K", .keying, correct: true)
        m.record("M", .listening, correct: true)
        #expect(m.daily.count == 2)
    }

    @Test func thirtiethAnswerMeetsTheGoal() {
        let m = makeApp(fixture: "tenUnlocked")
        for _ in 0..<29 { m.record("K", .keying, correct: true) }
        #expect(!m.daily.isMet)
        #expect(m.daily.fraction == 29.0 / 30.0)
        m.record("K", .keying, correct: true)
        #expect(m.daily == DailyStatus(count: 30, goal: 30, isMet: true, streak: 1))
        m.record("K", .keying, correct: true)
        #expect(m.daily.count == 31)
        #expect(m.daily.fraction == 1)
    }
}

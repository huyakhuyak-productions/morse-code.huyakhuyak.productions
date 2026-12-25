import Foundation
import Testing
import MorseCore
@testable import MorseLamp

@MainActor
struct AppModelTests {
    @Test func automaticAnswerModeSwitchesAtTen() {
        let m = AppModel(store: MemoryStateStore(), launch: .init(arguments: []))
        #expect(m.resolvedAnswerMode() == .choices)
        m.state = LaunchConfiguration.fixtures["tenUnlocked"]!(Self.day)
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
        var s = LaunchConfiguration.fixtures["aboutToUnlock"]!(Self.day)
        #expect(!s.progress.isSetSolid(UnlockPace.standard.rule))
        s.progress.log("M", .keying, correct: true, rule: UnlockPace.standard.rule)
        #expect(s.progress.pendingUnlock)
        #expect(s.settings.pace == .standard)
        #expect(AppModel(store: MemoryStateStore(), launch: .init(arguments: [])).rule == UnlockPace.relaxed.rule)
    }

    @Test func listeningBehindFixtureIsSixtyPercentThere() {
        let s = LaunchConfiguration.fixtures["listeningBehind"]!(Self.day)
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
        // A build-2 learner: 12 correct K and M in both skills is solid under relaxed but not strict,
        // and the reveal never fired because the file was saved before pendingUnlock existed in this shape.
        var saved = LaunchConfiguration.fixtures["fresh"]!(Self.day)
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
        #expect(m.state.progress.pendingUnlock)             // solid under relaxed
    }

    @Test func aStandardSaveFromBeforeRelaxedBecameTheDefaultUnlocksUnderRelaxedAtLaunch() throws {
        var saved = AppState()
        saved.settings.pace = .standard
        let attemptsBetweenTheRelaxedAndStandardFloors = 6
        for _ in 0..<attemptsBetweenTheRelaxedAndStandardFloors {
            for skill in Skill.allCases {
                saved.progress.log("K", skill, correct: true, rule: UnlockPace.standard.rule)
                saved.progress.log("M", skill, correct: true, rule: UnlockPace.standard.rule)
            }
        }
        #expect(!saved.progress.pendingUnlock)

        var file = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(saved)) as? [String: Any])
        var settings = try #require(file["settings"] as? [String: Any])
        #expect(settings.removeValue(forKey: "movedFromStandardToRelaxedPace") != nil)
        file["settings"] = settings
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "state.json")
        try JSONSerialization.data(withJSONObject: file).write(to: url)

        let model = AppModel(store: FileStateStore(url: url), launch: .init(arguments: []))
        #expect(model.state.settings.pace == .relaxed)
        #expect(model.rule == UnlockPace.relaxed.rule)
        #expect(model.state.progress.pendingUnlock)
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

    private static let day = DayKey("2026-11-24")!

    static let kyiv = TimeZone(identifier: "Europe/Kyiv")!

    /// Noon on 24 November 2026 in Kyiv.
    static let noon = ISO8601DateFormatter().date(from: "2026-11-24T10:00:00Z")!

    func makeApp(fixture: String, clock: WallClock? = nil, reminders: (any ReminderScheduling)? = nil) -> AppModel {
        AppModel(
            store: MemoryStateStore(),
            launch: .init(arguments: ["MorseLamp", "--fixture", fixture]),
            clock: clock ?? .fixed(Self.noon, timeZone: Self.kyiv),
            reminders: reminders
        )
    }

    /// An app with the reminder switch on and notifications allowed, and the recorder behind it.
    private func makeReminding(fixture: String, authorization: ReminderAuthorization = .authorized) -> (AppModel, RecordingReminders) {
        let recorder = RecordingReminders(authorization)
        let m = makeApp(fixture: fixture, reminders: recorder)
        m.state.settings.reminderOn = true
        return (m, recorder)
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

    /// A clock the test can move.
    private final class Hands: @unchecked Sendable {
        var date: Date
        init(_ date: Date) { self.date = date }
    }

    private func movableClock(_ hands: Hands) -> WallClock {
        let zone = Self.kyiv
        return WallClock(now: { hands.date }, timeZone: { zone })
    }

    @Test func answerAfterMidnightLandsOnTheNewDay() {
        // 23:59 on the 24th in Kyiv.
        let hands = Hands(ISO8601DateFormatter().date(from: "2026-11-24T21:59:00Z")!)
        let m = makeApp(fixture: "tenUnlocked", clock: movableClock(hands))
        m.record("K", .keying, correct: true)
        hands.date = hands.date.addingTimeInterval(120)
        m.record("K", .keying, correct: true)
        #expect(m.today == DayKey("2026-11-25"))
        #expect(m.daily.count == 1)
        #expect(m.state.days.count(on: DayKey("2026-11-24")!) == 1)
    }

    @Test func meterDropsToZeroOnRefreshDay() {
        let hands = Hands(ISO8601DateFormatter().date(from: "2026-11-24T21:59:00Z")!)
        let store = MemoryStateStore()
        let m = AppModel(store: store, launch: .init(arguments: ["MorseLamp", "--fixture", "tenUnlocked"]), clock: movableClock(hands))
        m.record("K", .keying, correct: true)
        let savesBefore = store.saved.count
        m.refreshDay()
        #expect(store.saved.count == savesBefore)  // same day: nothing to do
        hands.date = hands.date.addingTimeInterval(120)
        m.refreshDay()
        #expect(m.daily.count == 0)
        #expect(store.saved.count == savesBefore + 1)
    }

    @Test func refreshDayPrunes() {
        let hands = Hands(Self.noon)
        let m = makeApp(fixture: "tenUnlocked", clock: movableClock(hands))
        let old = DayKey("2026-11-24")!.advanced(by: -200)
        m.state.days.add(on: old, goal: 1)
        m.record("K", .keying, correct: true)  // the window is counted back from the newest logged day
        hands.date = hands.date.addingTimeInterval(24 * 3600)
        m.refreshDay()
        #expect(m.state.days.count(on: old) == 0)
    }

    /// Most days the app is closed before midnight, so tidying has to happen at launch too.
    @Test func launchPrunesOldDays() throws {
        let old = DayKey("2026-11-24")!.advanced(by: -200)
        var saved = AppState()
        saved.days.add(on: old, goal: 1)
        saved.days.add(on: DayKey("2026-11-23")!, goal: 1)
        let store = MemoryStateStore()
        try store.save(saved)
        let m = AppModel(store: store, launch: .init(arguments: ["MorseLamp"]), clock: .fixed(Self.noon, timeZone: Self.kyiv))
        #expect(m.state.days.count(on: old) == 0)
        #expect(m.daily.streak == 1)
    }

    @Test func midnightTimerRollsTheDayOver() async throws {
        // Half a second before midnight on the 24th in Kyiv, on a clock that keeps running.
        let start = ISO8601DateFormatter().date(from: "2026-11-24T21:59:59Z")!.addingTimeInterval(0.5)
        let m = makeApp(fixture: "tenUnlocked", clock: .running(from: start, timeZone: Self.kyiv))
        m.record("K", .keying, correct: true)
        m.watchForMidnight()
        #expect(m.today == DayKey("2026-11-24"))
        try await Task.sleep(for: .milliseconds(1500))
        #expect(m.today == DayKey("2026-11-25"))
        #expect(m.daily.count == 0)
    }

    @Test func resetClearsTheDayLogAndKeepsTheReminderChoices() {
        let m = makeApp(fixture: "tenUnlocked")
        m.state.settings.dailyGoal = .short
        m.state.settings.reminderOn = true
        m.state.settings.reminderMinutes = 480
        m.state.reminderAsked = true
        for _ in 0..<15 { m.record("K", .keying, correct: true) }
        #expect(m.daily.streak == 1)
        m.resetProgress()
        #expect(m.state.days == DayLog())
        #expect(m.daily == DailyStatus(count: 0, goal: 15, isMet: false, streak: 0))
        #expect(m.state.settings.reminderOn)
        #expect(m.state.settings.reminderMinutes == 480)
        #expect(m.state.reminderAsked)
    }

    @Test func goalAlmostMetFixtureMeetsOnOneAnswer() {
        let m = makeApp(fixture: "goalAlmostMet")
        #expect(m.daily == DailyStatus(count: 29, goal: 30, isMet: false, streak: 4))
        #expect(m.state.progress.unlockedCount == 10)
        m.record("K", .keying, correct: true)
        #expect(m.daily == DailyStatus(count: 30, goal: 30, isMet: true, streak: 5))
    }

    @Test func goalMetFixtureReadsFive() {
        #expect(makeApp(fixture: "goalMet").daily == DailyStatus(count: 30, goal: 30, isMet: true, streak: 5))
    }

    @Test func streakBrokenFixtureReadsZero() {
        let m = makeApp(fixture: "streakBroken")
        #expect(m.daily == DailyStatus(count: 0, goal: 30, isMet: false, streak: 0))
        #expect(m.state.days.hasMetAnyDay)
    }

    @Test func olderFixturesHaveNoDayHistory() {
        #expect(makeApp(fixture: "tenUnlocked").state.days == DayLog())
    }

    @Test func loweringTheGoalMeetsToday() {
        let m = makeApp(fixture: "tenUnlocked")
        for _ in 0..<20 { m.record("K", .keying, correct: true) }
        m.state.settings.dailyGoal = .short
        m.goalChanged()
        #expect(m.daily == DailyStatus(count: 20, goal: 15, isMet: true, streak: 1))
    }

    @Test func raisingTheGoalKeepsAMetDay() {
        let m = makeApp(fixture: "goalMet")
        m.state.settings.dailyGoal = .long
        m.goalChanged()
        #expect(m.daily == DailyStatus(count: 30, goal: 60, isMet: true, streak: 5))
        #expect(m.daily.fraction == 1)  // "Done" beside a half-full bar would contradict itself
    }

    @Test func changingTheGoalIsSaved() {
        let store = MemoryStateStore()
        let m = AppModel(store: store, launch: .init(arguments: ["MorseLamp", "--fixture", "tenUnlocked"]), clock: .fixed(Self.noon, timeZone: Self.kyiv))
        for _ in 0..<20 { m.record("K", .keying, correct: true) }
        m.state.settings.dailyGoal = .short
        m.goalChanged()
        #expect(store.saved.last?.days.isMet(on: Self.day) == true)
    }

    @Test func raisingTheGoalOnAnOpenDayLeavesItOpen() {
        let m = makeApp(fixture: "goalAlmostMet")
        m.state.settings.dailyGoal = .long
        m.goalChanged()
        #expect(m.daily == DailyStatus(count: 29, goal: 60, isMet: false, streak: 4))
    }

    // MARK: Reminders

    @Test func backgroundSchedulesWithTheRemainingCount() async {
        let (m, recorder) = makeReminding(fixture: "goalAlmostMet")
        m.sceneEnteredBackground()
        await m.pendingSync?.value
        #expect(recorder.plans.last?.first == ReminderRequest(id: "goal-2026-11-24", day: Self.day, minutes: 1140, title: "Morse Lamp", body: "1 to go today."))
        #expect(recorder.plans.last?.count == 14)
        #expect(m.reminderAuthorization == .authorized)
    }

    @Test func meetingTheGoalDropsTodaysReminder() async {
        let (m, recorder) = makeReminding(fixture: "goalAlmostMet")
        m.record("K", .keying, correct: true)
        await m.pendingSync?.value
        #expect(recorder.plans.last?.first?.id == "goal-2026-11-25")
        #expect(recorder.plans.last?.first?.body == "30 answers keep day 6 going.")
    }

    @Test func anOrdinaryAnswerDoesNotReschedule() async {
        let (m, recorder) = makeReminding(fixture: "tenUnlocked")
        m.record("K", .keying, correct: true)
        await m.pendingSync?.value
        #expect(recorder.plans.isEmpty)
    }

    @Test func resetReschedules() async {
        let (m, recorder) = makeReminding(fixture: "goalMet")
        m.resetProgress()
        await m.pendingSync?.value
        #expect(recorder.plans.last?.first?.body == "30 to go today.")
    }

    @Test func changingTheGoalReschedules() async {
        let (m, recorder) = makeReminding(fixture: "goalAlmostMet")
        m.state.settings.dailyGoal = .long
        m.goalChanged()
        await m.pendingSync?.value
        #expect(recorder.plans.last?.first?.body == "31 to go today.")
    }

    @Test func offSchedulesNothing() async {
        let (m, recorder) = makeReminding(fixture: "goalAlmostMet")
        m.state.settings.reminderOn = false
        await m.syncReminders()
        #expect(recorder.plans.last == [])
    }

    @Test func deniedSchedulesNothingAndIsRemembered() async {
        let (m, recorder) = makeReminding(fixture: "goalAlmostMet", authorization: .denied)
        await m.syncReminders()
        #expect(recorder.plans.last == [])
        #expect(m.reminderAuthorization == .denied)
    }

    /// Suspended overnight: coming back is a new day before any answer is given.
    @Test func becomingActiveOnANewDayStartsTheMeterAgain() async {
        let hands = Hands(Self.noon)
        let recorder = RecordingReminders(.authorized)
        let m = makeApp(fixture: "goalMet", clock: movableClock(hands), reminders: recorder)
        m.state.settings.reminderOn = true
        hands.date = hands.date.addingTimeInterval(24 * 3600)
        m.sceneBecameActive()
        await m.pendingSync?.value
        #expect(m.today == DayKey("2026-11-25"))
        #expect(m.daily == DailyStatus(count: 0, goal: 30, isMet: false, streak: 5))
        #expect(recorder.plans.last?.first?.id == "goal-2026-11-25")
        #expect(recorder.plans.last?.first?.body == "30 to go today.")
    }

    @Test func fixturesNeverTouchTheSystem() {
        let m = AppModel(store: MemoryStateStore(), launch: .init(arguments: ["MorseLamp", "--fixture", "fresh"]))
        #expect(m.reminders is NullReminders)
        let scripted = AppModel(store: MemoryStateStore(), launch: .init(arguments: ["MorseLamp", "--fixture", "fresh", "--reminders", "denied"]))
        #expect(scripted.reminders is ScriptedReminders)
        let reset = AppModel(store: MemoryStateStore(), launch: .init(arguments: ["MorseLamp", "--reset-state"]))
        #expect(reset.reminders is NullReminders)
    }
}

extension AppModelTests {
    @Test func turningOnAsksOnceAndSchedules() async {
        let recorder = RecordingReminders(.undetermined)
        let m = makeApp(fixture: "goalAlmostMet", reminders: recorder)
        await m.setReminder(true)
        #expect(m.state.settings.reminderOn)
        #expect(m.reminderAuthorization == .authorized)
        #expect(recorder.plans.last?.count == 14)
    }

    @Test func refusingTheSystemPromptTurnsTheSwitchBackOff() async {
        let recorder = RecordingReminders(.undetermined, grants: false)
        let m = makeApp(fixture: "goalAlmostMet", reminders: recorder)
        await m.setReminder(true)
        #expect(!m.state.settings.reminderOn)
        #expect(m.reminderAuthorization == .denied)
        #expect(recorder.plans.last == [])
    }

    /// Denied earlier in iOS Settings: the switch stays on so the screen can show the way back.
    @Test func turningOnWhileDeniedKeepsTheIntent() async {
        let recorder = RecordingReminders(.denied)
        let m = makeApp(fixture: "goalAlmostMet", reminders: recorder)
        await m.setReminder(true)
        #expect(m.state.settings.reminderOn)
        #expect(m.reminderAuthorization == .denied)
        #expect(recorder.plans.last == [])
    }

    @Test func turningOffClearsThePlan() async {
        let recorder = RecordingReminders(.authorized)
        let m = makeApp(fixture: "goalAlmostMet", reminders: recorder)
        await m.setReminder(true)
        await m.setReminder(false)
        #expect(!m.state.settings.reminderOn)
        #expect(recorder.plans.last == [])
    }
}

extension AppModelTests {
    private func offerApp(fixture: String, _ status: ReminderAuthorization) async -> AppModel {
        let m = makeApp(fixture: fixture, reminders: RecordingReminders(status))
        await m.syncReminders()
        return m
    }

    @Test func offerWaitsForTheFirstMetDay() async {
        #expect(await !offerApp(fixture: "tenUnlocked", .undetermined).isReminderOfferDue)
        // Any met day will do, not only today: this fixture met its goal on the four days before.
        #expect(await offerApp(fixture: "goalAlmostMet", .undetermined).isReminderOfferDue)
        #expect(await offerApp(fixture: "goalMet", .undetermined).isReminderOfferDue)
    }

    @Test func offerIsMadeOnlyOnce() async {
        let store = MemoryStateStore()
        let m = AppModel(
            store: store, launch: .init(arguments: ["MorseLamp", "--fixture", "goalMet"]),
            clock: .fixed(Self.noon, timeZone: Self.kyiv), reminders: RecordingReminders(.undetermined)
        )
        await m.syncReminders()
        #expect(m.isReminderOfferDue)
        m.closeReminderOffer()
        #expect(!m.isReminderOfferDue)
        #expect(store.saved.last?.reminderAsked == true)
        #expect(!m.state.settings.reminderOn)
    }

    @Test func offerIsNotMadeWhenIOSHasAlreadyAnswered() async {
        #expect(await !offerApp(fixture: "goalMet", .denied).isReminderOfferDue)
        #expect(await !offerApp(fixture: "goalMet", .authorized).isReminderOfferDue)
    }

    @Test func offerIsNotMadeWhenRemindersAreAlreadyOn() async {
        let m = await offerApp(fixture: "goalMet", .undetermined)
        m.state.settings.reminderOn = true
        #expect(!m.isReminderOfferDue)
    }

    @Test func acceptingTheOfferTurnsRemindersOn() async {
        let m = await offerApp(fixture: "goalMet", .undetermined)
        await m.acceptReminderOffer()
        #expect(m.state.settings.reminderOn)
        #expect(m.state.reminderAsked)
        #expect(m.reminderAuthorization == .authorized)
        #expect(!m.isReminderOfferDue)
    }
}

extension AppModelTests {
    /// On, then off before the system prompt is answered: "Allow" must not turn the switch back on.
    @Test func theLastTapWinsOverALatePermissionAnswer() async {
        let gate = GatedReminders()
        let m = makeApp(fixture: "tenUnlocked", reminders: gate)
        let turningOn = Task { await m.setReminder(true) }
        while !gate.isAsking { await Task.yield() }
        await m.setReminder(false)
        gate.answer(true)
        await turningOn.value
        #expect(!m.state.settings.reminderOn)
    }

    /// The app was killed with the system prompt up: the switch was saved on, iOS was never
    /// answered. Left alone, the switch would sit on with nothing scheduled and nothing to explain it.
    @Test func aSwitchLeftOnWithoutAnAnswerTurnsOff() async {
        let (m, _) = makeReminding(fixture: "goalAlmostMet", authorization: .undetermined)
        await m.syncReminders()
        #expect(!m.state.settings.reminderOn)
    }

    @Test func refusingAfterTheOfferNeverOffersAgain() async {
        let m = makeApp(fixture: "goalMet", reminders: RecordingReminders(.undetermined, grants: false))
        await m.syncReminders()
        await m.acceptReminderOffer()
        #expect(m.state.reminderAsked)
        #expect(!m.state.settings.reminderOn)
        #expect(!m.isReminderOfferDue)
    }

    /// Two plans made in order must reach iOS in that order, however slow the first is.
    @Test func plansArriveInTheOrderTheyWereMade() async {
        let recorder = RecordingReminders(.authorized, slow: true)
        let m = makeApp(fixture: "goalAlmostMet", reminders: recorder)
        m.state.settings.reminderOn = true
        m.scheduleSync()
        // Let the first sync build its plan and get stuck handing it over.
        for _ in 0..<10 { await Task.yield() }
        m.record("K", .keying, correct: true)  // meets the goal and queues the second plan
        await m.pendingSync?.value
        #expect(recorder.plans.count == 2)
        #expect(recorder.plans.first?.first?.id == "goal-2026-11-24")
        #expect(recorder.plans.last?.first?.id == "goal-2026-11-25")
    }
}

extension AppModelTests {
    /// Reminders on and allowed, the app on screen at noon, and the first sync done.
    private func makeActive(fixture: String, activity: RecordingActivity) async -> (AppModel, RecordingReminders) {
        let recorder = RecordingReminders(.authorized)
        let m = AppModel(
            store: MemoryStateStore(), launch: .init(arguments: ["MorseLamp", "--fixture", fixture, "--silent-audio"]),
            clock: .fixed(Self.noon, timeZone: Self.kyiv), reminders: recorder, activity: activity
        )
        m.state.settings.reminderOn = true
        m.sceneBecameActive()
        await m.pendingSync?.value
        return (m, recorder)
    }

    /// The activity's own alert covers its day: a notification as well would ring twice.
    @Test func activityDayHasNoNotification() async {
        let activity = RecordingActivity()
        let (_, recorder) = await makeActive(fixture: "goalAlmostMet", activity: activity)
        #expect(activity.applied.last??.day == DayKey("2026-11-24"))
        #expect(recorder.plans.last?.first?.id == "goal-2026-11-25")
        #expect(recorder.plans.last?.count == 13)
    }

    @Test func failedRequestKeepsTheNotification() async {
        let (_, recorder) = await makeActive(fixture: "goalAlmostMet", activity: RecordingActivity(succeeds: false))
        #expect(recorder.plans.last?.first?.id == "goal-2026-11-24")
    }

    @Test func disabledActivitiesFallBackToNotification() async {
        let activity = RecordingActivity(enabled: false)
        let (_, recorder) = await makeActive(fixture: "goalAlmostMet", activity: activity)
        #expect(activity.applied == [nil])
        #expect(recorder.plans.last?.first?.id == "goal-2026-11-24")
    }

    @Test func meetingTheGoalMovesTheActivityToTomorrow() async {
        let activity = RecordingActivity()
        let (m, recorder) = await makeActive(fixture: "goalAlmostMet", activity: activity)
        m.record("K", .keying, correct: true)
        await m.pendingSync?.value
        let plan = activity.applied.last ?? nil
        #expect(plan?.day == DayKey("2026-11-25"))
        #expect(plan?.state == .init(count: 0, goal: 30, streak: 5))
        #expect(recorder.plans.last?.first?.id == "goal-2026-11-26")
    }

    @Test func eachCorrectAnswerUpdatesTheActivity() async {
        let activity = RecordingActivity()
        let (m, _) = await makeActive(fixture: "tenUnlocked", activity: activity)
        let appliedBefore = activity.applied.count
        m.record("K", .keying, correct: true)
        m.record("K", .keying, correct: false)
        await m.pendingSync?.value
        #expect(activity.updates == [.init(count: 1, goal: 30, streak: 0)])
        #expect(activity.applied.count == appliedBefore)
    }

    /// A request made from the background throws, and ending the pending activity to try would
    /// lose it: once the app has left the screen the activity is left as it stands.
    @Test func backgroundSyncLeavesTheActivityAlone() async {
        let activity = RecordingActivity()
        let (m, recorder) = await makeActive(fixture: "goalAlmostMet", activity: activity)
        let appliedBefore = activity.applied.count
        m.sceneEnteredBackground()
        await m.pendingSync?.value
        #expect(activity.applied.count == appliedBefore)
        #expect(recorder.plans.last?.first?.id == "goal-2026-11-25")
    }

    /// Leaving the screen is the last moment a pending activity can be given the latest count.
    @Test func leavingTheScreenRefreshesTheActivity() async {
        let activity = RecordingActivity()
        let (m, _) = await makeActive(fixture: "tenUnlocked", activity: activity)
        m.record("K", .keying, correct: true)
        m.sceneWillResignActive()
        await m.pendingSync?.value
        #expect((activity.applied.last ?? nil)?.state.count == 1)
    }

    @Test func turningRemindersOffEndsTheActivity() async {
        let activity = RecordingActivity()
        let (m, _) = await makeActive(fixture: "goalAlmostMet", activity: activity)
        await m.setReminder(false)
        #expect(activity.applied.last == .some(nil))
    }
}

/// Stands in for ActivityKit and keeps what it was asked to show.
final class RecordingActivity: GoalActivity, @unchecked Sendable {
    private let lock = NSLock()
    private var plans: [ActivityPlan?] = []
    private var states: [DailyGoalAttributes.ContentState] = []
    private let enabled: Bool
    private let succeeds: Bool

    /// `succeeds: false` is a request that iOS turns down.
    init(enabled: Bool = true, succeeds: Bool = true) {
        self.enabled = enabled
        self.succeeds = succeeds
    }

    var applied: [ActivityPlan?] { lock.withLock { plans } }
    var updates: [DailyGoalAttributes.ContentState] { lock.withLock { states } }
    var isEnabled: Bool { enabled }

    func apply(_ plan: ActivityPlan?) async -> Bool {
        lock.withLock { plans.append(plan) }
        return plan != nil && succeeds
    }

    func update(_ state: DailyGoalAttributes.ContentState) async {
        lock.withLock { states.append(state) }
    }
}

/// A notification centre whose permission prompt stays up until the test answers it.
final class GatedReminders: ReminderScheduling, @unchecked Sendable {
    private let lock = NSLock()
    private var status = ReminderAuthorization.undetermined
    private var waiting: CheckedContinuation<Bool, Never>?

    var isAsking: Bool { lock.withLock { waiting != nil } }

    func authorization() async -> ReminderAuthorization { lock.withLock { status } }

    func requestAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in lock.withLock { waiting = continuation } }
    }

    func answer(_ granted: Bool) {
        let continuation = lock.withLock {
            status = granted ? .authorized : .denied
            defer { waiting = nil }
            return waiting
        }
        continuation?.resume(returning: granted)
    }

    func replaceAll(with requests: [ReminderRequest]) async {}
}

/// Stands in for the notification centre and keeps every plan it was handed.
final class RecordingReminders: ReminderScheduling, @unchecked Sendable {
    private let lock = NSLock()
    private var status: ReminderAuthorization
    private var recorded: [[ReminderRequest]] = []

    private let grants: Bool
    private let slow: Bool

    /// `grants: false` is a learner who taps "Don't Allow" on the system prompt. `slow` makes
    /// every replacement give way first, as the real centre's calls do.
    init(_ status: ReminderAuthorization, grants: Bool = true, slow: Bool = false) {
        self.status = status
        self.grants = grants
        self.slow = slow
    }

    var plans: [[ReminderRequest]] { lock.withLock { recorded } }

    func authorization() async -> ReminderAuthorization { lock.withLock { status } }

    func requestAuthorization() async -> Bool {
        lock.withLock {
            if status == .undetermined { status = grants ? .authorized : .denied }
            return status == .authorized
        }
    }

    func replaceAll(with requests: [ReminderRequest]) async {
        if slow { for _ in 0..<200 { await Task.yield() } }
        lock.withLock { recorded.append(requests) }
    }
}

import Foundation
import MorseCore
import Observation
import os

/// The one source of truth for the running app: state, its store, and the lamp.
@MainActor @Observable
final class AppModel {
    var state: AppState
    let store: any StateStore
    let launch: LaunchConfiguration
    /// The wall clock, or a pretend one under `--now` and in tests.
    let clock: WallClock
    /// The day the learner is in, on the device's own calendar.
    private(set) var today: DayKey
    /// The notification centre, a scripted one under `--reminders`, or a silent one for fixtures.
    let reminders: any ReminderScheduling
    /// What iOS said about notifications the last time the reminders were synced.
    private(set) var reminderAuthorization = ReminderAuthorization.undetermined
    /// The latest reminder sync, for callers that need to wait for it.
    @ObservationIgnored private(set) var pendingSync: Task<Void, Never>?
    /// The Live Activity, or a stand-in that does nothing under a fixture.
    let activity: any GoalActivity
    /// The scene is on screen. A Live Activity can only be requested then.
    @ObservationIgnored private var sceneIsActive = false
    /// The day the Live Activity on the phone counts for, as far as the last sync knows.
    @ObservationIgnored private var activityDay: DayKey?
    /// Calls that are between turning the switch on and hearing iOS's answer.
    @ObservationIgnored private var promptsInFlight = 0
    /// The real engine, or the silent one under `--silent-audio`.
    let tone: any Tone
    let haptics = Haptics()
    let lamp = LampState()
    /// The unlock rule the learner's pace setting selects.
    var rule: UnlockRule { state.settings.pace.rule }

    /// How far the learner is from the next unlock under the current rule.
    var outlook: UnlockOutlook { UnlockOutlook(progress: state.progress, rule: rule) }
    /// Seeded when launched with `--rng-seed`, so drills replay the same prompts.
    @ObservationIgnored var rng: AnyRandomNumberGenerator

    private let logger = Logger(subsystem: LampLog.subsystem, category: "model")
    @ObservationIgnored private var midnightTask: Task<Void, Never>?

    init(
        store: any StateStore, launch: LaunchConfiguration, clock: WallClock? = nil,
        reminders: (any ReminderScheduling)? = nil, activity: (any GoalActivity)? = nil
    ) {
        self.store = store
        self.launch = launch
        // A launch from a fixture or a wiped state is a test or a screenshot: it must not leave
        // real notifications behind on the simulator.
        let staged = launch.fixture != nil || launch.resetState
        if let reminders {
            self.reminders = reminders
        } else if let scripted = launch.reminders {
            self.reminders = ScriptedReminders(scripted)
        } else if staged {
            self.reminders = NullReminders()
        } else {
            self.reminders = SystemReminders()
        }
        self.activity = activity ?? (staged ? NullGoalActivity() : SystemGoalActivity())
        let clock = clock ?? launch.now.map { WallClock.running(from: $0, timeZone: .current) } ?? .system
        self.clock = clock
        today = clock.today()
        let lamp = self.lamp
        tone = launch.silentAudio ? SilentTone(lamp: lamp) : ToneEngine(lamp: lamp, pitchHz: Settings().pitchHz)
        if let seed = launch.rngSeed {
            rng = AnyRandomNumberGenerator(SeededGenerator(seed: seed))
        } else {
            rng = AnyRandomNumberGenerator(SystemRandomNumberGenerator())
        }
        if let fixture = launch.fixture.flatMap({ LaunchConfiguration.fixtures[$0] }) {
            state = fixture(clock.today())
        } else if launch.resetState {
            state = AppState()
        } else {
            do {
                state = try store.load() ?? AppState()
            } catch {
                logger.error("Saved state unreadable, starting fresh: \(error, privacy: .public)")
                state = AppState()
            }
        }
        state.days.prune(asOf: today)
        refreshUnlock()
    }

    /// Flags the reveal when the set is already solid under the current pace. Never clears it.
    func refreshUnlock() {
        state.progress.refreshPendingUnlock(rule: rule)
    }

    /// Persists the current state. Failures are logged; the UI never sees them.
    func save() {
        do {
            try store.save(state)
        } catch {
            logger.error("Save failed: \(error, privacy: .public)")
        }
    }

    /// Today's count against the goal, and the streak.
    var daily: DailyStatus {
        DailyStatus(
            count: state.days.count(on: today),
            goal: state.settings.dailyGoal.rawValue,
            isMet: state.days.isMet(on: today),
            streak: state.days.streak(asOf: today)
        )
    }

    /// The one way a scored answer enters the app: it updates the letter's record and, when
    /// correct, today's count. Saving stays with the caller, which has more state to settle.
    func record(_ character: Character, _ skill: Skill, correct: Bool) {
        refreshDay()
        let logged = state.progress.log(character, skill, correct: correct, rule: rule)
        guard logged, correct else { return }
        let metNow = state.days.add(on: today, goal: state.settings.dailyGoal.rawValue)
        if metNow {
            // The answer that meets the goal changes tomorrow's reminder and ends today's activity.
            scheduleSync()
        } else {
            let state = DailyGoalAttributes.ContentState(
                count: state.days.count(on: today), goal: state.settings.dailyGoal.rawValue, streak: state.days.streak(asOf: today)
            )
            enqueue { [activity] in await activity.update(state) }
        }
    }

    // MARK: Reminders

    /// Asks iOS where notifications stand and replaces the scheduled reminders with a fresh plan.
    func syncReminders(touchingActivity: Bool? = nil) async {
        // A sync can get its turn just after midnight, before anything else has noticed the day.
        refreshDay()
        let authorization = await reminders.authorization()
        reminderAuthorization = authorization
        // On, but iOS was never answered and no prompt is up: the app was closed mid-prompt.
        // Nothing can be scheduled and nothing on screen would say why, so the switch goes back off.
        if authorization == .undetermined, state.settings.reminderOn, promptsInFlight == 0 {
            state.settings.reminderOn = false
            save()
        }
        // The Live Activity first: the day it covers gets no notification, or the phone would
        // ring twice. Off screen it is left alone, because a request from the background fails
        // and ending the pending activity to try would lose it.
        if touchingActivity ?? sceneIsActive {
            let plan = ReminderPlanner.activityPlan(
                log: state.days, today: today, clock: clock, settings: state.settings,
                authorization: authorization, activitiesEnabled: activity.isEnabled
            )
            activityDay = await activity.apply(plan) ? plan?.day : nil
        }
        let requests = ReminderPlanner.plan(
            log: state.days, today: today, nowMinutes: clock.minutesIntoDay(), settings: state.settings,
            authorization: authorization, activityDay: activityDay
        )
        await reminders.replaceAll(with: requests)
    }

    /// Turns the daily reminder on or off. Turning it on asks iOS for permission the first time;
    /// a refusal leaves it off. If notifications were refused earlier the switch stays on, so
    /// Settings can show the way to iOS Settings.
    func setReminder(_ on: Bool) async {
        // The intent is written before anything is awaited, and afterwards only a refusal changes
        // it: a tap that arrives while the system prompt is up must not be undone by "Allow".
        state.settings.reminderOn = on
        if on {
            promptsInFlight += 1
            if await reminders.authorization() == .undetermined, await !reminders.requestAuthorization() {
                state.settings.reminderOn = false
            }
            promptsInFlight -= 1
        }
        save()
        scheduleSync()
        await pendingSync?.value
    }

    /// Home should offer reminders: the learner has finished a day, has not been asked, has not
    /// turned them on, and iOS has not been asked either.
    var isReminderOfferDue: Bool {
        !state.reminderAsked && !state.settings.reminderOn && state.days.hasMetAnyDay
            && reminderAuthorization == .undetermined
    }

    /// The learner took the offer: on to the system's permission prompt.
    func acceptReminderOffer() async {
        state.reminderAsked = true
        await setReminder(true)
    }

    /// The offer left the screen, answered or dismissed. It is never made again; the switch in
    /// Settings is the way back.
    func closeReminderOffer() {
        state.reminderAsked = true
        save()
    }

    /// Queues a sync behind any that is still running, so plans reach iOS in the order they were made.
    func scheduleSync() {
        // Whether the app is on screen is settled now, not when the sync gets its turn.
        let onScreen = sceneIsActive
        enqueue { [weak self] in await self?.syncReminders(touchingActivity: onScreen) }
    }

    /// Runs `work` after everything queued before it.
    private func enqueue(_ work: @escaping @MainActor () async -> Void) {
        let previous = pendingSync
        pendingSync = Task {
            await previous?.value
            await work()
        }
    }

    /// The scene is on screen: catch a day that changed while the app was away, and plan again.
    func sceneBecameActive() {
        sceneIsActive = true
        refreshDay()
        watchForMidnight()
        scheduleSync()
    }

    /// The scene is about to leave the screen: the last moment a Live Activity that has not
    /// appeared yet can be given today's latest count.
    func sceneWillResignActive() {
        guard sceneIsActive else { return }
        scheduleSync()
    }

    /// The scene left the screen: go quiet, save, and leave reminders that match what was done today.
    func sceneEnteredBackground() {
        sceneIsActive = false
        tone.stopAll()
        save()
        scheduleSync()
    }

    /// The goal size changed: a day that already has enough answers is met at once. A day that
    /// was met under the old goal stays met.
    func goalChanged() {
        refreshDay()
        state.days.apply(goal: state.settings.dailyGoal.rawValue, on: today)
        save()
        scheduleSync()
    }

    /// Moves to a new day when the wall clock has: the meter starts again and old days are
    /// tidied away. Does nothing while the day is the same.
    func refreshDay() {
        let now = clock.today()
        guard now != today else { return }
        today = now
        state.days.prune(asOf: now)
        save()
        scheduleSync()
    }

    /// Keeps a timer armed for the next local midnight, so an open app rolls over by itself.
    /// A changed clock or time zone is caught separately, by the system's notification.
    func watchForMidnight() {
        midnightTask?.cancel()
        midnightTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let wait = self?.secondsUntilMidnight() else { return }
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled else { return }
                self?.refreshDay()
            }
        }
    }

    /// A touch past midnight, so the day has changed by the time the timer fires.
    private func secondsUntilMidnight() -> Double {
        max(0, clock.nextMidnight().timeIntervalSince(clock.now())) + 0.05
    }

    /// Automatic means choices until ten characters are unlocked, then the keyboard.
    func resolvedAnswerMode() -> AnswerMode {
        switch state.settings.answerMode {
        case .automatic: state.progress.unlockedCount < 10 ? .choices : .keyboard
        case .choices: .choices
        case .keyboard: .keyboard
        }
    }

    /// True when more of this drill will not unlock the next letter, the other drill would, and
    /// no nudge has been shown yet in this drill for the newest letter. No side effects.
    func isNudgeDue(in drill: Drill) -> Bool {
        let skill: Skill = switch drill {
        case .keying: .keying
        case .listening: .listening
        }
        return UnlockOutlook.suggestsSwitching(from: skill, progress: state.progress, rule: rule)
            && !state.nudges.contains(Nudge(drill: drill, character: state.progress.newest))
    }

    /// The nudge is on screen: it never shows again in this drill for the newest letter.
    func recordNudge(in drill: Drill) {
        state.nudges.append(Nudge(drill: drill, character: state.progress.newest))
        save()
    }

    /// Back to K and M, with the rhythm forgotten, the streak gone, no guided rounds or nudges
    /// pending and the first-run hints back. Settings and the reminder choices stay.
    func resetProgress() {
        state.progress.reset()
        state.days = DayLog()
        state.estimator = DitEstimator()
        state.guided = nil
        state.nudges = []
        state.hasKeyed = false
        state.hasListened = false
        save()
        scheduleSync()
    }

    /// Forget the learned dit length only.
    func relearnRhythm() {
        state.estimator = DitEstimator()
        save()
    }
}

/// Type-erased generator so the picker's `inout some RandomNumberGenerator` can take either source.
nonisolated struct AnyRandomNumberGenerator: RandomNumberGenerator {
    private var base: any RandomNumberGenerator

    init(_ base: some RandomNumberGenerator) {
        self.base = base
    }

    mutating func next() -> UInt64 {
        base.next()
    }
}

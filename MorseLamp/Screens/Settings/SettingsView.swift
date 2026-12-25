import MorseCore
import SwiftUI

/// The spec's settings copy, in one place so tests can pin it.
nonisolated enum SettingsCopy {
    static func answerModeExplanation(_ mode: AnswerMode) -> String {
        switch mode {
        case .automatic: "Choices until 10 letters are unlocked, then the keyboard."
        case .choices: "A few candidates every time."
        case .keyboard: "The full grid every time."
        }
    }

    static func paceLabel(_ pace: UnlockPace) -> String {
        switch pace {
        case .relaxed: "Relaxed"
        case .standard: "Standard"
        case .strict: "Strict"
        }
    }

    static func paceExplanation(_ pace: UnlockPace) -> String {
        switch pace {
        case .relaxed: "New letters come quickly. Expect to revisit some."
        case .standard: "The Koch 90% rule, trimmed for one tap at a time."
        case .strict: "Each letter seasons for 20 rounds in both skills first."
        }
    }

    static func goalLabel(_ goal: DailyGoal) -> String {
        "\(goal.rawValue)"
    }

    static let goalExplanation = "Correct answers a day, in either drill."
    static let reminderExplanation = "One notification a day, only while the goal is open."
    static let reminderDenied = "Notifications are off for Morse Lamp in iOS Settings."

    /// Minutes after midnight as the locale writes a time: "19:00" or "7:00 PM".
    static func reminderTime(_ minutes: Int, locale: Locale = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let moment = calendar.date(from: DateComponents(year: 2001, month: 1, day: 1, hour: minutes / 60, minute: minutes % 60)) ?? .now
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.timeZone = .gmt
        style.locale = locale
        return moment.formatted(style)
    }
    static let speedExplanation = "15 or above trains your ear best"
    static func keyPositionLabel(_ position: KeyPosition) -> String {
        switch position {
        case .bottom: "Bottom"
        case .raised: "Raised"
        case .high: "High"
        }
    }

    static func keyPositionExplanation(_ position: KeyPosition) -> String {
        switch position {
        case .bottom: "The key sits at the bottom edge of the screen."
        case .raised: "The key sits a fifth of the way up the screen."
        case .high: "The key sits a third of the way up, where a thumb rests."
        }
    }

    static let previousLetterExplanation = "Above the letter to key, the letter that is one dot or dash shorter: W above P."
    static let showsCodesExplanation = "Off is how Morse is taught: hear a letter before you see it."
    static let relearnTitle = "Relearn my rhythm?"
    static let relearnMessage = "The key will measure your dot length again from your next matched characters."
    static let resetTitle = "Reset all progress?"
    static let resetMessage = "This locks everything except K and M and clears your streak."
}

/// Six groups of custom controls bound straight to the saved settings. Every change saves.
struct SettingsView: View {
    private enum Focus: Hashable { case relearn, reset }

    @State private var confirmingRelearn = false
    @State private var confirmingReset = false
    @State private var pitchSounding = false
    @State private var toneUser = ToneUser()
    @AccessibilityFocusState private var focus: Focus?

    @Environment(AppModel.self) private var app
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        @Bindable var app = app
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 36) {
                    group("Daily goal") {
                        LampSegmented("Goal", selection: $app.state.settings.dailyGoal, label: SettingsCopy.goalLabel)
                        explanation(SettingsCopy.goalExplanation)
                        LampSwitch("Daily reminder", explanation: SettingsCopy.reminderExplanation, isOn: reminderOn)
                        if app.state.settings.reminderOn {
                            LampSlider(
                                "Remind at", value: reminderMinutes, in: 360...1380, step: 15,
                                format: { SettingsCopy.reminderTime(Int($0.rounded())) },
                                onRelease: { app.scheduleSync() }
                            )
                            .transition(.opacity)
                            if app.reminderAuthorization == .denied {
                                // The switch cannot fix this one: only iOS Settings can, so the way there is a button.
                                VStack(alignment: .leading, spacing: 12) {
                                    explanation(SettingsCopy.reminderDenied)
                                    PrimaryButton("Open iOS Settings", role: .muted) {
                                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                                    }
                                }
                                .transition(.opacity)
                            }
                        }
                    }
                    group("Keying") {
                        LampSwitch("Strict timing", isOn: $app.state.settings.strictTiming)
                        LampSegmented("Key position", selection: $app.state.settings.keyPosition, label: SettingsCopy.keyPositionLabel)
                        explanation(SettingsCopy.keyPositionExplanation(app.state.settings.keyPosition))
                        LampSwitch("Previous letter", explanation: SettingsCopy.previousLetterExplanation, isOn: $app.state.settings.showsPreviousLetter)
                        PrimaryButton("Relearn my rhythm", role: .muted) { confirmingRelearn = true }
                            .accessibilityFocused($focus, equals: .relearn)
                    }
                    group("Listening") {
                        LampSegmented("Answer with", selection: $app.state.settings.answerMode) { mode in
                            switch mode {
                            case .automatic: "Automatic"
                            case .choices: "Choices"
                            case .keyboard: "Keyboard"
                            }
                        }
                        explanation(SettingsCopy.answerModeExplanation(app.state.settings.answerMode))
                        LampSlider("Character speed", value: wpm, in: 10...30, step: 1) { "\(Int($0)) wpm" }
                        explanation(SettingsCopy.speedExplanation)
                        PrimaryButton("Play sample", role: .muted) { playSample() }
                    }
                    group("Sound") {
                        LampSlider(
                            "Pitch",
                            value: $app.state.settings.pitchHz,
                            in: 400...900,
                            step: 10,
                            format: { "\(Int($0)) Hz" },
                            onDrag: { hz in
                                app.tone.setPitch(hz)
                                if !pitchSounding {
                                    pitchSounding = true
                                    app.tone.keyDown()
                                }
                            },
                            onRelease: {
                                pitchSounding = false
                                app.tone.keyUp()
                            }
                        )
                        LampSwitch("Haptics", isOn: $app.state.settings.haptics)
                    }
                    group("Appearance") {
                        LampSegmented("Theme", selection: $app.state.settings.theme) { theme in
                            switch theme {
                            case .system: "System"
                            case .dark: "Dark"
                            case .light: "Light"
                            }
                        }
                        LampSwitch("Codes on letters", explanation: SettingsCopy.showsCodesExplanation, isOn: $app.state.settings.showsCodes)
                    }
                    group("Progress") {
                        LampSegmented("Unlock pace", selection: $app.state.settings.pace, label: SettingsCopy.paceLabel)
                        explanation(SettingsCopy.paceExplanation(app.state.settings.pace))
                        PrimaryButton("Reset progress", role: .mutedDestructive) { confirmingReset = true }
                            .accessibilityFocused($focus, equals: .reset)
                    }
                }
                // On the whole column, not the one group: the groups below move when the reminder rows
                // come and go, and a change that arrives from iOS (a refusal, a return from iOS Settings)
                // has no animation of its own.
                .animation(.lamp(0.2), value: app.state.settings.reminderOn)
                .animation(.lamp(0.2), value: app.reminderAuthorization)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await app.tone.start(for: toneUser)
            app.tone.setPitch(app.state.settings.pitchHz)
        }
        .onDisappear {
            app.tone.stop(for: toneUser)
            app.save()
        }
        .onBackgroundReturn {
            // The app stops the engine on background; Play sample and the pitch preview need it back.
            await app.tone.start(for: toneUser)
        }
        .onChange(of: app.state.settings) { _, settings in
            app.haptics.isEnabled = settings.haptics
            app.tone.setPitch(settings.pitchHz)
            app.save()
        }
        .onChange(of: app.state.settings.pace) { _, _ in
            app.refreshUnlock()
        }
        .onChange(of: app.state.settings.dailyGoal) { _, _ in
            app.goalChanged()
        }
        .confirmSheet(
            isPresented: $confirmingRelearn,
            title: SettingsCopy.relearnTitle,
            message: SettingsCopy.relearnMessage,
            destructiveTitle: "Relearn",
            onDismiss: { focus = .relearn }
        ) {
            app.relearnRhythm()
        }
        .confirmSheet(
            isPresented: $confirmingReset,
            title: SettingsCopy.resetTitle,
            message: SettingsCopy.resetMessage,
            destructiveTitle: "Reset",
            onDismiss: { focus = .reset }
        ) {
            app.resetProgress()
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(palette.fg)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScale())
            .accessibilityIdentifier("back")
            .accessibilityLabel("Back")
            Text("Settings")
                .font(LampFont.title(22))
                .foregroundStyle(palette.fg)
                .accessibilityAddTraits(.isHeader)
            Spacer()
        }
        .padding(.horizontal, 8)
        // Its own container, like the drill top bar: otherwise the back button's accessibility node
        // swallows the scroll view after a reset and covers the whole screen.
        .accessibilityElement(children: .contain)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(title)
                .font(LampFont.title(15, relativeTo: .subheadline))
                .foregroundStyle(palette.fgDim)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    /// The one explanatory line a group is allowed; it crossfades when its control changes.
    private func explanation(_ text: String) -> some View {
        CrossfadeText(text)
            .font(LampFont.body(14, relativeTo: .footnote))
            .foregroundStyle(palette.fgDim)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Moves the switch at once, then asks iOS if it has to. A refusal turns it back off.
    private var reminderOn: Binding<Bool> {
        Binding(
            get: { app.state.settings.reminderOn },
            set: { on in
                app.state.settings.reminderOn = on
                Task { await app.setReminder(on) }
            }
        )
    }

    /// The slider works in Double; the setting is whole minutes after midnight.
    private var reminderMinutes: Binding<Double> {
        Binding(
            get: { Double(app.state.settings.reminderMinutes) },
            set: { app.state.settings.reminderMinutes = Int($0.rounded()) }
        )
    }

    /// The slider works in Double; the setting is whole words per minute.
    private var wpm: Binding<Double> {
        Binding(
            get: { Double(app.state.settings.wpm) },
            set: { app.state.settings.wpm = Int($0.rounded()) }
        )
    }

    private func playSample() {
        guard let code = Morse.code(for: "K") else { return }
        let schedule = PlaybackSchedule(code: code, wpm: app.state.settings.wpm)
        Task { _ = await app.tone.play(schedule) }
    }
}

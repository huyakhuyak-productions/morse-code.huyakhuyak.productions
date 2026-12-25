import MorseCore
import SwiftUI

/// Target glyph, readout of what you keyed, hint, status, and the paddle.
struct KeyingView: View {
    let practice: Character?
    @Binding var path: [Route]

    @State private var model: KeyingModel?
    @State private var reveal: RevealModel?
    @State private var showingNudge = false
    @State private var screen = KeyPlacement.Screen()
    /// "Listen now" was tapped: the sheet's dismissal must not resume this drill.
    @State private var tookNudge = false
    @AccessibilityFocusState private var promptFocused: Bool

    @Environment(AppModel.self) private var app
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(practice: Character?, path: Binding<[Route]>, model: KeyingModel? = nil) {
        self.practice = practice
        _path = path
        _model = State(initialValue: model)
    }

    var body: some View {
        ZStack {
            if let model, let reveal {
                RevealView(model: reveal) {
                    self.reveal = nil
                    model.resumeAfterReveal()
                }
                .transition(.opacity)
            } else if let model {
                drill(model)
                    .transition(.opacity)
            } else {
                Color.clear
            }
        }
        .animation(.lamp(0.32), value: reveal == nil)
        .onGeometryChange(for: KeyPlacement.Screen.self) { geometry in
            KeyPlacement.Screen(
                height: geometry.size.height + geometry.safeAreaInsets.top + geometry.safeAreaInsets.bottom,
                bottomSafeArea: geometry.safeAreaInsets.bottom
            )
        } action: { screen = $0 }
        .lampPresentation(isPresented: $showingNudge, onDismiss: {
            guard !tookNudge else { return }
            model?.dismissNudge()
            promptFocused = true
        }) {
            if let next = app.state.progress.next {
                NudgeSheet(isPresented: $showingNudge, from: .keying, next: next, character: app.nudgeCharacter) {
                    guard !path.isEmpty else { return }
                    tookNudge = true
                    model?.dismissNudge()
                    path[path.count - 1] = .listening
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            let model = self.model ?? KeyingModel(app: app, tone: app.tone, haptics: app.haptics, practice: practice)
            self.model = model
            await model.appear()
        }
        .onChange(of: model?.revealReady) { _, ready in
            guard let model, ready != nil, reveal == nil else { return }
            reveal = RevealModel(app: app, from: .keying, tone: model.tone, haptics: app.haptics)
        }
        .onChange(of: model?.nudgeReady) { _, ready in
            if ready == true { showingNudge = true }
        }
        .onDisappear { model?.disappear() }
        .onBackgroundReturn(leave: { model?.disappear() }) {
            // Under the reveal only the engine needs restarting; the drill resumes after "Keep going".
            if reveal != nil, let model { await app.tone.start(for: model.toneUser) } else { await model?.appear() }
        }
        .onChange(of: model?.didFinishPractice ?? false) { _, finished in
            if finished { dismiss() }
        }
    }

    private func drill(_ model: KeyingModel) -> some View {
        let progress = app.state.progress
        let isMatched = model.phase == .matched
        return VStack(spacing: 0) {
            DrillTopBar(unlocked: progress.unlockedCount, hasNext: progress.next != nil, nextFraction: app.outlook.fraction)
            Spacer(minLength: 0)
            if app.state.settings.showsPreviousLetter {
                PreviousLetter(of: model.target)
            }
            Text(String(model.target))
                .font(LampFont.glyph(212))
                .tracking(-0.05 * 212)
                .foregroundStyle(isMatched ? palette.accent : palette.fg)
                .scaleEffect(isMatched && !reduceMotion ? 1.03 : 1)
                .animation(.lamp(0.2), value: isMatched)
                .accessibilityIdentifier("target")
                .accessibilityFocused($promptFocused)
            readout(model)
                .accessibilityIdentifier("readout")
                .frame(minHeight: 16)
                .padding(.horizontal, 16)
                .padding(.top, 24)
                .modifier(Shake(trigger: model.shakeCount, enabled: !reduceMotion))
            Group {
                if let hint = model.hint {
                    CodeView(hint, scale: .hint, color: palette.fgDim)
                        .accessibilityIdentifier("hint")
                } else {
                    Color.clear
                }
            }
            .frame(height: 8)
            .padding(.top, 20)
            statusLine(model)
                .font(LampFont.body(17))
                .foregroundStyle(palette.fg)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .accessibilityIdentifier("status")
            Spacer(minLength: 0)
            PaddleView(
                onDown: { model.keyDown(at: $0) },
                onUp: { model.keyUp(at: $0) },
                enabled: model.phase == .keying,
                dit: model.dit
            )
            .padding(.horizontal, 16)
            Color.clear
                .frame(minHeight: KeyPlacement.smallestGapBelowKey, maxHeight: KeyPlacement.gapBelowKey(at: app.state.settings.keyPosition, on: screen))
                .layoutPriority(1)
        }
        .defersSystemGestures(on: .bottom)
    }

    @ViewBuilder
    private func readout(_ model: KeyingModel) -> some View {
        let color = readoutColor(model.phase)
        if app.state.settings.strictTiming, !model.keyed.isEmpty {
            StrictReadout(elements: model.keyed, presses: model.presses, dit: model.dit, color: color, faultedOrdinal: faultedOrdinal(model.phase))
        } else {
            KeyedReadout(elements: model.keyed, color: color)
        }
    }

    /// The live pattern updates instantly; every other status change crossfades, including the
    /// hand-over between the two (first press, submit), which fades rather than cuts.
    private func statusLine(_ model: KeyingModel) -> some View {
        let live = model.phase == .keying && !model.keyed.isEmpty
        return ZStack {
            Text(KeyingCopy.twoLinesOfStatus)
                .hidden()
                .accessibilityHidden(true)
            if live {
                // A run of presses has no end: the pattern keeps to one line and loses its start.
                Text(model.status)
                    .lineLimit(1)
                    .truncationMode(.head)
                    .transition(.opacity)
            } else {
                CrossfadeText(model.status).transition(.opacity)
            }
        }
        .animation(.lamp(0.2), value: live)
    }

    private func readoutColor(_ phase: KeyingModel.Phase) -> Color {
        switch phase {
        case .matched: palette.accent
        case .missed(let fault): fault == nil ? palette.bad : palette.warn
        case .keying, .hold: palette.fg
        }
    }

    private func faultedOrdinal(_ phase: KeyingModel.Phase) -> Int? {
        if case .missed(let fault) = phase { return fault?.ordinal }
        return nil
    }
}

/// What has been keyed so far, as dots and dashes. However many presses pile up, the row
/// shrinks to the width it is given instead of pushing the screen wider.
private struct KeyedReadout: View {
    let elements: [Element]
    let color: Color

    var body: some View {
        FittedRow(height: ReadoutMetrics.unit, spacing: ReadoutMetrics.unit) {
            ForEach(Array(elements.enumerated()), id: \.offset) { _, element in
                Capsule().fill(color).nominalWidth(ReadoutMetrics.width(of: element))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Code(elements: elements).spokenDescription)
    }
}

/// Strict timing: each element at its real length over a ghost of the ideal one or three units.
private struct StrictReadout: View {
    let elements: [Element]
    let presses: [Press]
    let dit: TimeInterval
    let color: Color
    let faultedOrdinal: Int?

    @Environment(\.palette) private var palette

    var body: some View {
        FittedRow(height: ReadoutMetrics.unit, spacing: ReadoutMetrics.unit) {
            ForEach(Array(zip(elements, presses).enumerated()), id: \.offset) { index, pair in
                let (element, press) = pair
                let ideal = ReadoutMetrics.width(of: element)
                let actual = ReadoutMetrics.width(ofPressLasting: press.duration, dit: dit)
                let slot = max(ideal, actual)
                // The row decides how wide the slot ends up; both capsules keep their share of it.
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.muted2).frame(width: geometry.size.width * ideal / slot)
                        Capsule().fill(faultedOrdinal == index + 1 ? palette.warn : color).frame(width: geometry.size.width * actual / slot)
                    }
                    .frame(width: geometry.size.width, height: geometry.size.height, alignment: .leading)
                }
                .nominalWidth(slot)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Code(elements: elements).spokenDescription)
    }
}

private struct PreviousLetter: View {
    private let previous: Character?

    @Environment(\.palette) private var palette

    init(of target: Character) {
        previous = Morse.previous(of: target)
    }

    var body: some View {
        ZStack {
            if let previous {
                CrossfadeText(String(previous))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(KeyingCopy.previousLetter(previous))
                    .accessibilityAddTraits(.isStaticText)
                    .accessibilityIdentifier("previous-letter")
                    .transition(.opacity)
            }
        }
        .font(LampFont.glyph(PreviousLetterMetrics.glyphSize))
        .foregroundStyle(palette.fgDim)
        .frame(height: PreviousLetterMetrics.slotHeight)
        .animation(.lamp(0.2), value: previous)
    }
}

nonisolated enum PreviousLetterMetrics {
    static let glyphSize: CGFloat = 28
    static let slotHeight: CGFloat = 32
}

nonisolated enum KeyingCopy {
    static let twoLinesOfStatus = " \n "

    static func previousLetter(_ previous: Character) -> String {
        "Previous letter \(previous)"
    }
}

/// Sizes of the keying readout: a dot is one unit, a dash three, like the `.full` code scale.
nonisolated enum ReadoutMetrics {
    static let unit: CGFloat = CodeScale.full.dot
    /// A press held far past a dash already reads as too long; drawing all of it would leave
    /// no room for the rest of the row.
    static let longestPressUnits: CGFloat = 8
    static let shortestPressWidth: CGFloat = 6

    static func width(of element: Element) -> CGFloat {
        element == .dot ? CodeScale.full.dot : CodeScale.full.dash
    }

    static func width(ofPressLasting duration: TimeInterval, dit: TimeInterval) -> CGFloat {
        guard dit > 0, duration.isFinite else { return shortestPressWidth }
        return min(longestPressUnits * unit, max(shortestPressWidth, CGFloat(duration / dit) * unit))
    }
}

/// One horizontal shake: three 6 pt cycles over 320 ms. Nothing under Reduce Motion.
private struct Shake: ViewModifier {
    let trigger: Int
    let enabled: Bool

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 0.0, trigger: trigger) { view, x in
            view.offset(x: enabled ? x : 0)
        } keyframes: { _ in
            KeyframeTrack {
                LinearKeyframe(6, duration: 0.053)
                LinearKeyframe(-6, duration: 0.053)
                LinearKeyframe(6, duration: 0.053)
                LinearKeyframe(-6, duration: 0.053)
                LinearKeyframe(6, duration: 0.053)
                LinearKeyframe(0, duration: 0.055)
            }
        }
    }
}

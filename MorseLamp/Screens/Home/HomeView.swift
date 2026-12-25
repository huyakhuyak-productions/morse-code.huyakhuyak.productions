import MorseCore
import SwiftUI

/// The grid is the dashboard and the reference sheet. One sentence above it, two doors below.
struct HomeView: View {
    @Binding var path: [Route]

    @State private var showingSheet = false
    @State private var sheetCharacter: Character = "K"
    @State private var showingReminderOffer = false
    @AccessibilityFocusState private var focusedCell: Character?

    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette

    var body: some View {
        let progress = model.state.progress
        let summary = HomeSummary(progress: progress, rule: model.rule)
        let outlook = model.outlook
        // Silent on the first run and while letters are slipping: the sentence already says what to do.
        let caption: HomeCells.Caption? = progress.hasLoggedAttempts && summary.kind != .slipping
            ? HomeCells.caption(for: outlook.advice) : nil
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                HStack(spacing: 8) {
                    Dash(scale: .hint, color: palette.fg)
                    Dash(scale: .hint, color: palette.fg)
                }
                // Decorative. Ignoring the children first is what actually removes the shapes'
                // container from the tree; hidden alone left an unlabeled 56 x 8 element.
                .accessibilityElement(children: .ignore)
                .accessibilityHidden(true)
                Spacer()
                DailyMeter(model.daily, style: .full)
                    .padding(.trailing, 4)
                Button { open(.settings) } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(palette.fg)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressScale())
                .accessibilityIdentifier("settings")
                .accessibilityLabel("Settings")
            }
            // Its own container, like the drill and settings headers (see DrillTopBar).
            .accessibilityElement(children: .contain)
            CrossfadeText(summary.runs, size: 17)
                .foregroundStyle(palette.fg)
                .fixedSize(horizontal: false, vertical: true)
            // Rows in stacks, not a lazy grid: a grid cannot give height back, and on the smallest
            // phone the page is taller than the screen unless the cells do.
            VStack(spacing: HomeGrid.gap) {
                ForEach(HomeGrid.rows, id: \.self) { row in
                    HStack(spacing: HomeGrid.gap) {
                        ForEach(row, id: \.self) { character in
                            let state = HomeCells.state(of: character, in: progress, nextFraction: outlook.fraction)
                            CellView(
                                character: character,
                                state: state,
                                showsCode: model.state.settings.showsCodes
                            ) {
                                // Like the doors: a cell tapped while a screen slides in must
                                // not leave a sheet waiting under that screen.
                                guard path.isEmpty else { return }
                                sheetCharacter = character
                                showingSheet = true
                            }
                            .accessibilityFocused($focusedCell, equals: character)
                        }
                    }
                }
            }
            // Ahead of the spacer below, so the cells reach their full height wherever there is room.
            .layoutPriority(1)
            Spacer(minLength: 0)
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 6) {
                    PrimaryButton("Listen") { open(.listening) }
                    captionView(.listening, caption: caption, identifier: "caption-listening")
                }
                VStack(spacing: 6) {
                    PrimaryButton("Key") { open(.keying(practice: nil)) }
                    captionView(.keying, caption: caption, identifier: "caption-keying")
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .toolbar(.hidden, for: .navigationBar)
        .modifier(CharacterSheetPresenter(isPresented: $showingSheet, character: sheetCharacter, onDismiss: {
            focusedCell = sheetCharacter
        }) { character in
            open(.keying(practice: character))
        })
        .lampPresentation(isPresented: $showingReminderOffer, onDismiss: { model.closeReminderOffer() }) {
            ReminderOfferSheet(isPresented: $showingReminderOffer, minutes: model.state.settings.reminderMinutes) {
                Task { await model.acceptReminderOffer() }
            }
        }
        // Runs each time Home comes on screen, so the offer follows the drill that met the goal.
        .task {
            // Through the queue like every other sync, so two plans cannot interleave on their way to iOS.
            model.scheduleSync()
            await model.pendingSync?.value
            // Home may have been covered while that ran. An offer armed under a pushed screen
            // would block the drill's swipe back and be sitting there on return.
            guard !Task.isCancelled, path.isEmpty else { return }
            if model.isReminderOfferDue, !showingSheet { showingReminderOffer = true }
        }
    }
}

extension HomeView {
    /// Opens a screen from Home, once. Home's buttons still take taps while the screen they
    /// opened slides in, and a second tap used to push a second copy on top of the first.
    private func open(_ route: Route) {
        guard path.isEmpty else { return }
        path = [route]
    }

    /// One line under a button. Empty when the other drill is the suggested one; the row keeps its height.
    private func captionView(_ skill: Skill, caption: HomeCells.Caption?, identifier: String) -> some View {
        let text = caption?.skill == skill ? caption?.text ?? "" : ""
        let font = LampFont.body(13, relativeTo: .footnote)
        return ZStack {
            // Reserves one line at the current Dynamic Type size, so a caption never moves the buttons.
            Text(" ").font(font).hidden().accessibilityHidden(true)
            CrossfadeText(text)
                .font(font)
                .foregroundStyle(palette.fgDim)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier(identifier)
                .accessibilityHidden(text.isEmpty)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Presents `CharacterSheet` with the shared scrim and slide.
private struct CharacterSheetPresenter: ViewModifier {
    @Binding var isPresented: Bool
    let character: Character
    let onDismiss: () -> Void
    let onPractice: (Character) -> Void

    func body(content: Content) -> some View {
        content.lampPresentation(isPresented: $isPresented, onDismiss: onDismiss) {
            CharacterSheet(isPresented: $isPresented, character: character, onPractice: onPractice)
        }
    }
}

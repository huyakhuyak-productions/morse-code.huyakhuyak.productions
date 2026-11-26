import SwiftUI

/// Today's count against the goal. Compact is the figure alone, for the drill top bar; full
/// adds the streak and a short bar, for Home.
struct DailyMeter: View {
    enum Style { case compact, full }

    let status: DailyStatus
    let style: Style

    @Environment(\.palette) private var palette

    static let barWidth: CGFloat = 56

    init(_ status: DailyStatus, style: Style) {
        self.status = status
        self.style = style
    }

    var body: some View {
        HStack(spacing: 8) {
            if style == .full {
                CrossfadeText(DailyCopy.streak(status.streak))
                    .font(font)
                    .monospacedDigit()
                    .foregroundStyle(palette.fgDim)
                bar
            }
            CrossfadeText(DailyCopy.count(status))
                .font(font)
                .monospacedDigit()
                .foregroundStyle(status.isMet ? palette.accentText : palette.fgDim)
                // Without this the outgoing figure turns accent at once and then fades.
                .animation(.lamp(0.2), value: status.isMet)
        }
        .fixedSize()
        // One element with one sentence: the figure alone ("12/30") reads badly aloud.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(style == .full ? DailyCopy.spokenWithStreak(status) : DailyCopy.spoken(status))
        .accessibilityAddTraits(.isStaticText)
        .accessibilityIdentifier("daily-meter")
    }

    private var font: Font { LampFont.body(15, relativeTo: .subheadline) }

    private var bar: some View {
        Capsule()
            .fill(palette.muted2)
            .frame(width: Self.barWidth, height: 4)
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(palette.accent)
                    .frame(width: Self.barWidth * status.fraction)
                    .distanceAnimation(status.fraction)
            }
    }
}

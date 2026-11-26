import ActivityKit
import SwiftUI
import WidgetKit

/// Today's goal on the Lock Screen and in the Dynamic Island: the same count, bar and streak the
/// app's headers show, plus the time left in the day.
struct DailyGoalLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DailyGoalAttributes.self) { context in
            LockScreenGoal(status: context.state.status, midnight: context.attributes.midnight, isStale: context.isStale)
        } dynamicIsland: { context in
            // The island is always black, whatever the phone's appearance.
            let palette = Palette.dark
            let status = context.state.status
            let midnight = context.attributes.midnight
            let isOver = context.isStale || midnight <= .now
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(DailyCopy.count(status))
                        .font(LampFont.title(22))
                        .monospacedDigit()
                        .foregroundStyle(palette.fg)
                        .padding(.leading, 4)
                        .accessibilityLabel(GoalActivityCopy.spoken(status))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if status.streak > 0 {
                        Text(DailyCopy.streak(status.streak))
                            .font(LampFont.body(15, relativeTo: .subheadline))
                            .foregroundStyle(palette.fgDim)
                            .padding(.trailing, 4)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 10) {
                        GoalBar(fraction: status.fraction, palette: palette)
                            .accessibilityHidden(true)
                        TimeLeft(midnight: midnight, isOver: isOver, palette: palette)
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                Text(DailyCopy.count(status))
                    .font(.custom(LampFont.names.medium, fixedSize: 15))
                    .monospacedDigit()
                    .foregroundStyle(palette.accentText)
                    .accessibilityLabel(GoalActivityCopy.spoken(status))
            } compactTrailing: {
                if isOver {
                    Text(GoalActivityCopy.dayOverShort)
                        .font(.custom(LampFont.names.medium, fixedSize: 15))
                        .foregroundStyle(palette.fgDim)
                } else {
                    // A timer text takes all the width it is offered, which would stretch the island.
                    Text(timerInterval: min(.now, midnight)...midnight, countsDown: true)
                        // The island has no room to grow: a fixed size, and wide enough for "10:59:59".
                        .font(.custom(LampFont.names.medium, fixedSize: 15))
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                        .minimumScaleFactor(0.8)
                        .lineLimit(1)
                        .foregroundStyle(palette.fgDim)
                        .frame(width: 64)
                }
            } minimal: {
                Circle()
                    .stroke(palette.muted2, lineWidth: 3)
                    .overlay {
                        Circle()
                            .trim(from: 0, to: status.fraction)
                            .stroke(palette.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .padding(3)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(GoalActivityCopy.spoken(status))
            }
            .keylineTint(palette.accent)
        }
    }
}

extension DailyGoalAttributes.ContentState {
    /// The same shape the app's meter draws from, so both use one set of rules and words.
    var status: DailyStatus {
        DailyStatus(count: count, goal: goal, isMet: count >= goal, streak: streak)
    }
}

private struct LockScreenGoal: View {
    let status: DailyStatus
    let midnight: Date
    let isStale: Bool

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = Palette.resolve(colorScheme)
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(DailyCopy.count(status))
                    .font(LampFont.title(22))
                    .monospacedDigit()
                    .foregroundStyle(palette.fg)
                Spacer(minLength: 12)
                // A streak of nothing is not worth a line on the Lock Screen.
                if status.streak > 0 {
                    Text(DailyCopy.streak(status.streak))
                        .font(LampFont.body(15, relativeTo: .subheadline))
                        .foregroundStyle(palette.fgDim)
                }
            }
            GoalBar(fraction: status.fraction, palette: palette)
            }
            // One element for the count, bar and streak; the time left stays its own, so VoiceOver reads it.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(GoalActivityCopy.spoken(status))
            TimeLeft(midnight: midnight, isOver: isStale || midnight <= .now, palette: palette)
        }
        .padding(16)
        // The card has a fixed height; the app's own cap keeps large text inside it.
        .lampDynamicTypeCap()
        .activityBackgroundTint(palette.bg)
        .activitySystemActionForegroundColor(palette.fg)
    }
}

/// The 4 pt capsule the app's Home header uses, at whatever width it is given.
private struct GoalBar: View {
    let fraction: Double
    let palette: Palette

    var body: some View {
        Capsule()
            .fill(palette.muted2)
            .frame(height: 4)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(palette.accent)
                        .frame(width: proxy.size.width * fraction)
                }
            }
    }
}

/// The countdown to midnight. Nothing on the phone can end the activity when the day ends while
/// the app is asleep, so past midnight (or once iOS marks it stale) it says so and stops counting.
private struct TimeLeft: View {
    let midnight: Date
    let isOver: Bool
    let palette: Palette

    var body: some View {
        Group {
            if isOver {
                Text(GoalActivityCopy.dayOver)
            } else {
                Text("\(Text(timerInterval: min(.now, midnight)...midnight, countsDown: true)) \(GoalActivityCopy.leftToday)")
                    .monospacedDigit()
            }
        }
        .font(LampFont.body(15, relativeTo: .subheadline))
        .foregroundStyle(palette.fgDim)
    }
}

private let previewAttributes = DailyGoalAttributes(day: "2026-11-24", midnight: .now.addingTimeInterval(5 * 3600))

#Preview("Lock Screen", as: .content, using: previewAttributes) {
    DailyGoalLiveActivity()
} contentStates: {
    DailyGoalAttributes.ContentState(count: 12, goal: 30, streak: 5)
    DailyGoalAttributes.ContentState(count: 0, goal: 30, streak: 0)
    DailyGoalAttributes.ContentState(count: 30, goal: 30, streak: 6)
}

#Preview("Compact", as: .dynamicIsland(.compact), using: previewAttributes) {
    DailyGoalLiveActivity()
} contentStates: {
    DailyGoalAttributes.ContentState(count: 12, goal: 30, streak: 5)
}

#Preview("Minimal", as: .dynamicIsland(.minimal), using: previewAttributes) {
    DailyGoalLiveActivity()
} contentStates: {
    DailyGoalAttributes.ContentState(count: 12, goal: 30, streak: 5)
}

#Preview("Expanded", as: .dynamicIsland(.expanded), using: previewAttributes) {
    DailyGoalLiveActivity()
} contentStates: {
    DailyGoalAttributes.ContentState(count: 12, goal: 30, streak: 5)
}

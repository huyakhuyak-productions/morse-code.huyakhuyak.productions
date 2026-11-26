import Foundation
import SwiftUI

/// The words of the one-time reminder offer.
nonisolated enum ReminderOfferCopy {
    static let title = "Same time tomorrow?"
    /// Names the time: "tomorrow" alone could be read as the hour the learner practised today.
    static func message(at minutes: Int, locale: Locale = .current) -> String {
        "One reminder a day at \(SettingsCopy.reminderTime(minutes, locale: locale)), only while the goal is open. Change it in Settings."
    }
    static let accept = "Remind me"
    static let decline = "Not now"
}

/// Offered once, on Home, after the first day the learner meets the goal. Accepting leads to the
/// system's own permission prompt; anything else closes the offer for good.
struct ReminderOfferSheet: View {
    @Binding var isPresented: Bool
    let minutes: Int
    let onAccept: () -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        LampSheet(isPresented: $isPresented, title: ReminderOfferCopy.title) {
            CrossfadeText(ReminderOfferCopy.message(at: minutes))
                .font(LampFont.body(15, relativeTo: .subheadline))
                .foregroundStyle(palette.fgDim)
            PrimaryButton(ReminderOfferCopy.accept) {
                onAccept()
                isPresented = false
            }
            PrimaryButton(ReminderOfferCopy.decline, role: .muted) {
                isPresented = false
            }
        }
    }
}

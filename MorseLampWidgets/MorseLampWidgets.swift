import SwiftUI
import WidgetKit

/// The extension exists for the daily goal Live Activity. It draws with the app's typeface,
/// which it has to register for itself: an extension is a separate process.
@main
struct MorseLampWidgets: WidgetBundle {
    init() {
        LampFont.registerBundledFonts()
    }

    var body: some Widget {
        DailyGoalLiveActivity()
    }
}

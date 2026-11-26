import SwiftUI

enum Route: Hashable {
    case keying(practice: Character?)
    case listening
    case settings
}

@main
struct MorseLampApp: App {
    @State private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase

    init() {
        LampFont.registerBundledFonts()
        let launch = LaunchConfiguration(arguments: ProcessInfo.processInfo.arguments)
        _model = State(initialValue: AppModel(store: FileStateStore(url: FileStateStore.defaultURL()), launch: launch))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(model.lamp)
                .preferredColorScheme(model.state.settings.theme.colorScheme)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                model.sceneEnteredBackground()
                finishRemindersBeforeSuspension()
            case .inactive: model.sceneWillResignActive()
            case .active: model.sceneBecameActive()
            default: break
            }
        }
    }
}

extension MorseLampApp {
    /// Asks iOS for the few seconds the reminder sync needs. Without this the app can be
    /// suspended half way through, and a later kill would leave the schedule as it stood then.
    private func finishRemindersBeforeSuspension() {
        let hold = BackgroundHold()
        hold.begin("reminders")
        Task {
            await model.pendingSync?.value
            hold.end()
        }
    }
}

/// A few seconds of running time after the app leaves the screen, given back as soon as the
/// work is done or when iOS says time is up, whichever comes first.
@MainActor
private final class BackgroundHold {
    private var token = UIBackgroundTaskIdentifier.invalid

    func begin(_ name: String) {
        token = UIApplication.shared.beginBackgroundTask(withName: name) { [self] in end() }
    }

    func end() {
        guard token != .invalid else { return }
        UIApplication.shared.endBackgroundTask(token)
        token = .invalid
    }
}

/// Resolves the palette from the effective appearance once, for every screen below.
private struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @State private var path: [Route] = []
    /// Lives here so it outlives every pushed screen; see `SwipeBack.swift`.
    @State private var swipeBack = SwipeBackDelegate()

    var body: some View {
        ZStack {
            LitBackground()
            NavigationStack(path: $path) {
                Group {
                    switch model.launch.screen {
                    case "controls": ControlsGallery()
                    default: HomeView(path: $path)
                    }
                }
                .navigationDestination(for: Route.self) { route in
                    Group {
                        switch route {
                        case .keying(let practice): KeyingView(practice: practice, path: $path)
                        case .listening: ListeningView(path: $path)
                        case .settings: SettingsView()
                        }
                    }
                    .swipeBackToPop(swipeBack)
                }
            }
            .environment(\.swipeBack, swipeBack)
        }
        .environment(\.palette, Palette.resolve(colorScheme))
        .lampDynamicTypeCap()
        .onAppear(perform: openRequestedScreen)
        .task { model.sceneBecameActive() }
        // Midnight and daylight saving arrive as a significant time change; a clock or time zone
        // set by hand has its own notices, and none of the three is promised for the others' cases.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in dayMayHaveChanged() }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in dayMayHaveChanged() }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemClockDidChange)) { _ in dayMayHaveChanged() }
    }

    private func dayMayHaveChanged() {
        model.refreshDay()
        model.watchForMidnight()
    }

    private func openRequestedScreen() {
        switch model.launch.screen {
        case "keying": path = [.keying(practice: model.launch.firstTarget)]
        case "listening": path = [.listening]
        case "settings": path = [.settings]
        default: break
        }
    }
}

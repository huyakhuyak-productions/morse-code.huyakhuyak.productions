/// The logging subsystem, shared by the app and its widget extension. It mirrors the app's
/// bundle id, and a unit test keeps the two equal.
nonisolated enum LampLog {
    static let subsystem = "productions.huyakhuyak.MorseLamp"
}

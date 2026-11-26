import Foundation
import Testing
@testable import MorseLamp

struct LaunchConfigurationTests {
    @Test func parsesNow() {
        let launch = LaunchConfiguration(arguments: ["MorseLamp", "--now", "2026-11-24T18:59:30"])
        let parts = Calendar(identifier: .gregorian).dateComponents(in: .current, from: launch.now!)
        #expect(parts.year == 2026 && parts.month == 11 && parts.day == 24)
        #expect(parts.hour == 18 && parts.minute == 59 && parts.second == 30)
    }

    @Test func ignoresAnUnreadableNow() {
        #expect(LaunchConfiguration(arguments: ["MorseLamp", "--now", "garbage"]).now == nil)
        #expect(LaunchConfiguration(arguments: ["MorseLamp"]).now == nil)
    }
}

import XCTest

final class KeyingUITests: XCTestCase {
    private var app: XCUIApplication!

    nonisolated override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(_ extra: [String] = [], fixture: String = "fresh") {
        app = XCUIApplication()
        app.launchArguments = ["--fixture", fixture, "--rng-seed", "1", "--silent-audio"] + extra
        app.launch()
    }

    /// Keys a display string such as "— · —" on the paddle: tap for a dot, hold for a dash.
    @MainActor
    private func key(_ display: String) {
        let paddle = app.otherElements["Key"]
        for symbol in display where symbol != " " {
            if symbol == "·" {
                paddle.tap()
            } else {
                paddle.press(forDuration: 0.4)
            }
        }
    }

    @MainActor
    func testMatchThenMissStatuses() {
        launch()
        app.buttons["Key"].tap()
        let targetText = app.staticTexts["target"]
        XCTAssertTrue(targetText.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["2 of 36 unlocked"].exists)   // nothing logged: no distance yet
        let target = targetText.label
        let display = Self.codes[target]!
        key(display)
        XCTAssertTrue(app.staticTexts["\(target)  \(display)"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.buttons["back"].frame.size, CGSize(width: 44, height: 44))

        // Wait for the next prompt, then key something wrong.
        let next = NSPredicate(format: "label != %@ OR exists == false", target)
        _ = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: next, object: targetText)], timeout: 3)
        XCTAssertTrue(targetText.waitForExistence(timeout: 2))
        let second = targetText.label
        key("· · · · · ·")
        XCTAssertTrue(app.staticTexts["\(second) is \(Self.codes[second]!)"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testTickRowReadsTheDistance() {
        launch(["--screen", "keying"], fixture: "listeningBehind")
        XCTAssertTrue(app.staticTexts["2 of 36 unlocked, next 60% there"].waitForExistence(timeout: 5))
    }

    /// One answer short of the goal: the count is in the top bar, and the answer that meets it reads done.
    @MainActor
    func testMeterTicksAndReadsDone() {
        launch(["--now", "2026-11-24T12:00:00", "--screen", "keying", "--first-target", "K"], fixture: "goalAlmostMet")
        let meter = app.staticTexts["daily-meter"]
        XCTAssertTrue(meter.waitForExistence(timeout: 5))
        XCTAssertEqual(meter.label, "29 of 30 today")
        XCTAssertEqual(app.staticTexts["target"].label, "K")
        key(Self.codes["K"]!)
        let done = NSPredicate(format: "label == %@", "Daily goal done")
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: done, object: meter)], timeout: 5), .completed)
        XCTAssertEqual(app.buttons.matching(identifier: "back").count, 1)
        XCTAssertEqual(app.buttons["back"].frame.size, CGSize(width: 44, height: 44))
    }

    /// Far more presses than any character has: the readout shrinks and the screen stays where it was.
    @MainActor
    func testALongRunOfPressesKeepsTheScreenInPlace() {
        launch(["--screen", "keying", "--first-target", "K"], fixture: "tenUnlocked")
        XCTAssertTrue(app.staticTexts["target"].waitForExistence(timeout: 5))
        let before = placement()
        let paddle = app.otherElements["Key"]
        // Three bursts, each inside the silence that would end the character.
        for _ in 0..<3 { paddle.tap(withNumberOfTaps: 10, numberOfTouches: 1) }
        let status = app.staticTexts["status"]
        XCTAssertTrue(status.exists)
        XCTAssertGreaterThan(status.label.count, 30, "the run was split before it could grow")
        XCTAssertEqual(placement(), before)
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(status.frame.minX, window.minX)
        XCTAssertLessThanOrEqual(status.frame.maxX, window.maxX)
    }

    /// Strict timing draws a press at its real length: a press held for seconds must not widen the screen.
    @MainActor
    func testAVeryLongPressKeepsTheScreenInPlace() {
        launch([], fixture: "tenUnlocked")
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.switches["Strict timing"].waitForExistence(timeout: 5))
        app.switches["Strict timing"].tap()
        app.buttons["back"].tap()
        app.buttons["Key"].tap()
        XCTAssertTrue(app.staticTexts["target"].waitForExistence(timeout: 5))
        let before = placement()
        app.otherElements["Key"].press(forDuration: 4)
        XCTAssertTrue(app.staticTexts["status"].exists)
        XCTAssertEqual(placement(), before)
    }

    /// Where the parts that must never move sit: the back button, the meter and the paddle.
    @MainActor
    private func placement() -> [CGRect] {
        [app.buttons["back"].frame, app.staticTexts["daily-meter"].frame, app.otherElements["Key"].frame]
    }

    private static let codes: [String: String] = ["K": "— · —", "M": "— —"]
}

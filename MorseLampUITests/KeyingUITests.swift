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
        let during = placement()
        let readout = app.otherElements["readout"]
        let window = app.windows.firstMatch.frame
        let readoutFrame = readout.frame
        // Read after the measurement: the long row was still drawn while it was taken.
        XCTAssertGreaterThan(readout.label.components(separatedBy: " ").count, 12, "the run was split or cleared before it was measured")
        XCTAssertEqual(during, before)
        XCTAssertGreaterThanOrEqual(readoutFrame.minX, window.minX)
        XCTAssertLessThanOrEqual(readoutFrame.maxX, window.maxX)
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
        let during = placement()
        // Read after the measurement: the held press was still drawn while it was taken.
        XCTAssertEqual(app.otherElements["readout"].label, "dash", "the press was cleared before it was measured")
        XCTAssertEqual(during, before)
    }

    @MainActor
    func testPreviousLetterShowsOnceSwitchedOn() {
        launch(["--first-target", "P"], fixture: "tenUnlocked")
        app.buttons["Key"].tap()
        XCTAssertTrue(app.staticTexts["target"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["target"].label, "P")
        XCTAssertFalse(app.staticTexts["previous-letter"].exists)
        let keyWithoutPreviousLetter = app.otherElements["Key"].frame
        app.buttons["back"].tap()

        app.buttons["Settings"].tap()
        XCTAssertTrue(app.switches["Previous letter"].waitForExistence(timeout: 5))
        app.switches["Previous letter"].tap()
        app.buttons["back"].tap()
        app.buttons["Key"].tap()

        let previous = app.staticTexts["previous-letter"]
        XCTAssertTrue(previous.waitForExistence(timeout: 5))
        XCTAssertEqual(previous.label, "Previous letter W")
        XCTAssertLessThanOrEqual(previous.frame.maxY, app.staticTexts["target"].frame.minY)
        XCTAssertEqual(app.otherElements["Key"].frame, keyWithoutPreviousLetter)
    }

    @MainActor
    func testKeyMovesUpWithTheKeyPositionSetting() throws {
        launch(["--first-target", "K"], fixture: "tenUnlocked")
        let window = app.windows.firstMatch.frame
        try XCTSkipIf(window.height < 800, "on a short phone the gap under the key gives way to the content")

        let homeIndicatorArea: CGFloat = 34
        let originalMargin: CGFloat = 20
        let halfKey: CGFloat = 52
        let bottom = (homeIndicatorArea + originalMargin + halfKey) / window.height
        XCTAssertEqual(keyCentreAsShareOfScreenHeightAboveBottomEdge(), bottom, accuracy: 0.002)
        choose(keyPosition: "Raised")
        XCTAssertEqual(keyCentreAsShareOfScreenHeightAboveBottomEdge(), 0.21, accuracy: 0.01)
        choose(keyPosition: "High")
        XCTAssertEqual(keyCentreAsShareOfScreenHeightAboveBottomEdge(), 0.30, accuracy: 0.01)
        choose(keyPosition: "Bottom")
        XCTAssertEqual(keyCentreAsShareOfScreenHeightAboveBottomEdge(), bottom, accuracy: 0.002)
    }

    @MainActor
    private func choose(keyPosition: String) {
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons[keyPosition].waitForExistence(timeout: 5))
        app.buttons[keyPosition].tap()
        XCTAssertTrue(app.buttons[keyPosition].isSelected)
        app.buttons["back"].tap()
    }

    @MainActor
    private func keyCentreAsShareOfScreenHeightAboveBottomEdge() -> CGFloat {
        app.buttons["Key"].tap()
        let paddle = app.otherElements["Key"]
        XCTAssertTrue(paddle.waitForExistence(timeout: 5))
        let window = app.windows.firstMatch.frame
        let share = (window.maxY - paddle.frame.midY) / window.height
        XCTAssertEqual(paddle.frame.height, 104, accuracy: 0.01)
        XCTAssertLessThan(app.staticTexts["target"].frame.maxY, paddle.frame.minY)
        app.buttons["back"].tap()
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        return share
    }

    /// Where the parts that must never move sit: the back button, the meter and the paddle.
    @MainActor
    private func placement() -> [CGRect] {
        [app.buttons["back"].frame, app.staticTexts["daily-meter"].frame, app.otherElements["Key"].frame]
    }

    private static let codes: [String: String] = ["K": "— · —", "M": "— —"]
}

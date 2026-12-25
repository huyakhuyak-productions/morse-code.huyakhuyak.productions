import XCTest

final class HomeUITests: XCTestCase {
    /// Home never scrolls, so on every phone its header stays under the status bar's edge and
    /// its captions above the bottom of the screen.
    @MainActor
    func testHomeStaysInsideTheScreen() {
        let app = XCUIApplication()
        app.launchArguments = ["--fixture", "goalAlmostMet", "--now", "2026-11-24T12:00:00", "--rng-seed", "1", "--silent-audio"]
        app.launch()
        let settings = app.buttons["settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        let window = app.windows.firstMatch.frame
        let statusBar: CGFloat = 20
        XCTAssertGreaterThanOrEqual(settings.frame.minY, statusBar)
        let caption = app.staticTexts["caption-listening"]
        XCTAssertTrue(caption.exists)
        XCTAssertLessThanOrEqual(caption.frame.maxY, window.maxY)
    }

    /// A double tap on a door opens one screen: a single back returns to Home.
    @MainActor
    func testADoubleTapOpensOneScreen() {
        for door in ["Listen", "Key"] {
            let app = XCUIApplication()
            app.launchArguments = ["--fixture", "tenUnlocked", "--rng-seed", "1", "--silent-audio"]
            app.launch()
            XCTAssertTrue(app.buttons[door].waitForExistence(timeout: 5), door)
            app.buttons[door].doubleTap()
            let back = app.buttons["back"]
            XCTAssertTrue(back.waitForExistence(timeout: 5), door)
            back.tap()
            XCTAssertTrue(back.waitForNonExistence(timeout: 3), door)
            XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 3), door)
        }
    }

    private var app: XCUIApplication!

    nonisolated override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(fixture: String) {
        app = XCUIApplication()
        app.launchArguments = ["--fixture", fixture, "--silent-audio"]
        app.launch()
    }

    @MainActor
    func testFreshHomeShowsFirstRunSentenceAndButtons() {
        launch(fixture: "fresh")
        XCTAssertTrue(app.staticTexts["Start with K and M. Key and listen to them until they stick, and R unlocks."].waitForExistence(timeout: 5))
        let listen = app.buttons["Listen"]
        let key = app.buttons["Key"]
        XCTAssertTrue(listen.exists)
        XCTAssertTrue(key.exists)
        XCTAssertLessThan(listen.frame.midX, key.frame.midX)
        XCTAssertFalse(app.staticTexts["M needs your ear"].exists)
        XCTAssertFalse(app.buttons["Q, locked"].isEnabled)
        app.buttons["K, new"].tap()
        XCTAssertTrue(app.buttons["Practice K"].waitForExistence(timeout: 2))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
        XCTAssertTrue(app.buttons["R, unlocks next"].waitForExistence(timeout: 2))
        app.buttons["R, unlocks next"].tap()
        XCTAssertTrue(app.staticTexts["Key and listen to K and M until they stick, and R unlocks."].waitForExistence(timeout: 2))
    }

    @MainActor
    func testListeningBehindShowsDistance() {
        launch(fixture: "listeningBehind")
        XCTAssertTrue(app.staticTexts["2 of 36 unlocked, 0 mastered. Listen to M a few more times and R unlocks."].waitForExistence(timeout: 5))
        let caption = app.staticTexts["M needs your ear"]
        XCTAssertTrue(caption.exists)
        XCTAssertLessThan(caption.frame.midX, app.buttons["Key"].frame.midX)
        let next = app.buttons["R, unlocks next, 60% there"]
        XCTAssertTrue(next.exists)
        next.tap()
        XCTAssertTrue(app.staticTexts["Listen to M a few more times and R unlocks."].waitForExistence(timeout: 2))
    }

    /// Off hides every letter's code, in the sheet too; the unlocked sheet keeps its play ring.
    @MainActor
    func testCodesSettingGovernsTheSheet() {
        launch(fixture: "tenUnlocked")
        let cell = app.buttons["R, new"]
        XCTAssertTrue(cell.waitForExistence(timeout: 5))
        cell.tap()
        XCTAssertTrue(app.buttons["Practice R"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["lamp"].exists)
        XCTAssertFalse(app.otherElements["code"].exists)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        XCTAssertTrue(app.buttons["Practice R"].waitForNonExistence(timeout: 2))
        // The next letter's sheet has neither code nor play ring while the switch is off.
        let next = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'W, unlocks next'")).firstMatch
        XCTAssertTrue(next.exists)
        next.tap()
        XCTAssertTrue(app.staticTexts["W"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.buttons["lamp"].exists)
        XCTAssertFalse(app.otherElements["code"].exists)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        XCTAssertTrue(app.staticTexts["W"].waitForNonExistence(timeout: 2))

        app.buttons["Settings"].tap()
        let codes = app.switches["Codes on letters"]
        app.swipeUp()
        XCTAssertTrue(codes.waitForExistence(timeout: 2))
        codes.tap()
        XCTAssertEqual(codes.value as? String, "on")
        app.buttons["back"].tap()

        XCTAssertTrue(cell.waitForExistence(timeout: 5))
        cell.tap()
        XCTAssertTrue(app.buttons["Practice R"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.otherElements["code"].exists)
        XCTAssertTrue(app.buttons["lamp"].exists)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        XCTAssertTrue(app.buttons["Practice R"].waitForNonExistence(timeout: 2))
        next.tap()
        XCTAssertTrue(app.staticTexts["W"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.otherElements["code"].exists)
        XCTAssertTrue(app.buttons["lamp"].exists)
    }

    @MainActor
    func testHomeHasNoNextCellWhenComplete() {
        launch(fixture: "complete")
        XCTAssertTrue(app.staticTexts["All 36 unlocked, 2 mastered."].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label ENDSWITH 'unlocks next'")).count, 0)
    }

    // MARK: Daily goal in the header

    @MainActor
    private func launchOnADay(fixture: String) -> XCUIElement {
        app = XCUIApplication()
        app.launchArguments = ["--fixture", fixture, "--silent-audio", "--now", "2026-11-24T12:00:00"]
        app.launch()
        let meter = app.staticTexts["daily-meter"]
        XCTAssertTrue(meter.waitForExistence(timeout: 5))
        return meter
    }

    @MainActor
    func testHeaderShowsStreakAndCount() {
        let meter = launchOnADay(fixture: "goalAlmostMet")
        XCTAssertEqual(meter.label, "29 of 30 today, 4 days")
        // The meter sits between the wordmark and the gear, and takes nothing from the gear's target.
        let gear = app.buttons["settings"]
        XCTAssertEqual(gear.frame.size, CGSize(width: 44, height: 44))
        XCTAssertLessThanOrEqual(meter.frame.maxX, gear.frame.minX)
    }

    @MainActor
    func testBrokenStreakReadsZeroDays() {
        XCTAssertEqual(launchOnADay(fixture: "streakBroken").label, "0 of 30 today, 0 days")
    }

    @MainActor
    func testMetDayReadsDone() {
        XCTAssertEqual(launchOnADay(fixture: "goalMet").label, "Daily goal done, 5 days")
    }

    // MARK: Reminder offer

    @MainActor
    private func launchWithTheOffer() {
        app = XCUIApplication()
        app.launchArguments = ["--fixture", "goalMet", "--silent-audio", "--now", "2026-11-24T12:00:00", "--reminders", "undetermined"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Same time tomorrow?"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testOfferSheetTurnsRemindersOn() {
        launchWithTheOffer()
        app.buttons["Remind me"].tap()
        XCTAssertTrue(app.staticTexts["Same time tomorrow?"].waitForNonExistence(timeout: 3))
        app.buttons["Settings"].tap()
        let reminder = app.switches["Daily reminder"]
        XCTAssertTrue(reminder.waitForExistence(timeout: 5))
        XCTAssertEqual(reminder.value as? String, "on")
    }

    @MainActor
    func testNotNowNeverAsksAgain() {
        launchWithTheOffer()
        app.buttons["Not now"].tap()
        XCTAssertTrue(app.staticTexts["Same time tomorrow?"].waitForNonExistence(timeout: 3))
        app.buttons["Settings"].tap()
        let reminder = app.switches["Daily reminder"]
        XCTAssertTrue(reminder.waitForExistence(timeout: 5))
        XCTAssertEqual(reminder.value as? String, "off")
        app.buttons["back"].tap()
        XCTAssertTrue(app.staticTexts["daily-meter"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Same time tomorrow?"].waitForExistence(timeout: 2))
    }

    /// A launch without a scripted permission never offers: tests and screenshots stay clear of the sheet.
    @MainActor
    func testFixtureWithoutScriptedPermissionShowsNoOffer() {
        app = XCUIApplication()
        app.launchArguments = ["--fixture", "goalMet", "--silent-audio", "--now", "2026-11-24T12:00:00"]
        app.launch()
        XCTAssertTrue(app.staticTexts["daily-meter"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Same time tomorrow?"].waitForExistence(timeout: 2))
    }
}

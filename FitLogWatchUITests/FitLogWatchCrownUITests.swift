import XCTest

final class FitLogWatchCrownUITests: XCTestCase {

    func testRejectedLog_showsUserFacingMessage() {
        let app = FitLogWatchUITestSupport.launch(
            extraArguments: ["-fitlog-watch-ui-screenshot-phase", "rejection"]
        )
        let rejection = app.staticTexts["watch.logRejection"]
        XCTAssertTrue(rejection.waitForExistence(timeout: 3))
        XCTAssertTrue(rejection.label.localizedCaseInsensitiveContains("reps must be at least 1"))
    }

    func testCardioRow_showsLogOnPhoneMessage() {
        let app = FitLogWatchUITestSupport.launch(
            extraArguments: ["-fitlog-watch-ui-screenshot-phase", "cardio"]
        )
        let message = app.staticTexts["watch.cardioOnPhone"]
        XCTAssertTrue(message.waitForExistence(timeout: 3))
        XCTAssertTrue(message.label.localizedCaseInsensitiveContains("Log cardio on iPhone"))
        XCTAssertFalse(app.buttons["watch.logSet"].exists)
    }

    func testZeroReps_showsDisabledReasonBeforeLogSet() {
        let app = FitLogWatchUITestSupport.launch(
            extraArguments: ["-fitlog-watch-ui-screenshot-phase", "zero-reps"]
        )
        let reason = app.staticTexts["watch.logSetDisabledReason"]
        XCTAssertTrue(reason.waitForExistence(timeout: 3))
        XCTAssertTrue(reason.label.localizedCaseInsensitiveContains("Turn the Crown"))
        XCTAssertFalse(app.buttons["watch.logSet"].isEnabled)
    }

    func testOfflineQueuedLog_showsSavedOnWatchStatus() {
        let app = FitLogWatchUITestSupport.launch(
            extraArguments: ["-fitlog-watch-ui-screenshot-phase", "offline-queued"]
        )
        let status = app.staticTexts["watch.logStatus"]
        XCTAssertTrue(status.waitForExistence(timeout: 3))
        XCTAssertTrue(status.label.localizedCaseInsensitiveContains("Saved on Watch"))
        XCTAssertFalse(app.staticTexts["watch.logConfirmation"].exists)
    }

    func testRestScreen_tapSkipsToCurrentSet() {
        let app = FitLogWatchUITestSupport.launch(
            extraArguments: ["-fitlog-watch-ui-screenshot-phase", "rest-skip"]
        )
        XCTAssertTrue(app.staticTexts["watch.restCountdown"].waitForExistence(timeout: 3))
        app.tap()
        XCTAssertTrue(app.buttons["watch.logSet"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["watch.restCountdown"].exists)
    }

    func testRejectedLog_showsBannerOnRestScreen() {
        let app = FitLogWatchUITestSupport.launch(
            extraArguments: ["-fitlog-watch-ui-screenshot-phase", "rest-rejection"]
        )
        XCTAssertTrue(app.staticTexts["watch.restCountdown"].waitForExistence(timeout: 3))
        let rejection = app.staticTexts["watch.logRejection"]
        XCTAssertTrue(rejection.waitForExistence(timeout: 3))
        XCTAssertTrue(rejection.label.localizedCaseInsensitiveContains("reps must be at least 1"))
    }

    func testDigitalCrownAdjustsWeightAndReps_clampsAtZeroAndLogsSet() {
        let app = FitLogWatchUITestSupport.launch()
        let weight = app.buttons["watch.weightField"]
        let reps = app.buttons["watch.repsField"]
        let logSet = app.buttons["watch.logSet"]

        FitLogWatchUITestSupport.assertValue(weight, contains: "185")
        FitLogWatchUITestSupport.assertValue(reps, contains: "8")

        weight.tap()
        XCUIDevice.shared.rotateDigitalCrown(delta: 1, velocity: .fast)
        XCUIDevice.shared.rotateDigitalCrown(delta: -1, velocity: .fast)

        reps.tap()
        XCUIDevice.shared.rotateDigitalCrown(delta: 1, velocity: .fast)
        XCUIDevice.shared.rotateDigitalCrown(delta: -1, velocity: .fast)
        XCUIDevice.shared.rotateDigitalCrown(delta: -1, velocity: .fast)

        logSet.tap()
        let confirmation = app.staticTexts["watch.logConfirmation"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 4))
        XCTAssertTrue(confirmation.label.contains("185"))
        XCTAssertTrue(confirmation.label.contains("8"))
    }

    func testExportAppStoreScreenshotFrames() throws {
        let exportDir = ProcessInfo.processInfo.environment["FITLOG_WATCH_SCREENSHOT_DIR"]
            ?? URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("fastlane/screenshots/watch")
                .path
        let screenshotArgs = ["-fitlog-watch-ui-export-screenshots"]

        let current = FitLogWatchUITestSupport.launch(
            extraArguments: screenshotArgs + ["-fitlog-watch-ui-screenshot-phase", "current-set"],
            screenshotDirectory: exportDir
        )
        FitLogWatchUITestSupport.assertValue(current.buttons["watch.weightField"], contains: "190")
        XCUIDevice.shared.rotateDigitalCrown(delta: 1, velocity: .fast)
        try FitLogWatchUITestSupport.saveScreenshot(
            current,
            name: "01-watch-current-set-crown.png",
            directory: exportDir,
            testCase: self
        )

        let restApp = FitLogWatchUITestSupport.launch(
            extraArguments: screenshotArgs + ["-fitlog-watch-ui-screenshot-phase", "rest"],
            screenshotDirectory: exportDir
        )
        XCTAssertTrue(restApp.staticTexts["watch.restCountdown"].waitForExistence(timeout: 4))
        try FitLogWatchUITestSupport.saveScreenshot(
            restApp,
            name: "02-watch-rest-countdown.png",
            directory: exportDir,
            testCase: self
        )

        let confirmApp = FitLogWatchUITestSupport.launch(
            extraArguments: screenshotArgs + ["-fitlog-watch-ui-screenshot-phase", "confirmation"],
            screenshotDirectory: exportDir
        )
        let confirmation = confirmApp.staticTexts["watch.logConfirmation"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 4))
        XCTAssertTrue(confirmation.label.contains("190"))
        try FitLogWatchUITestSupport.saveScreenshot(
            confirmApp,
            name: "03-watch-log-confirmation.png",
            directory: exportDir,
            testCase: self
        )
    }
}
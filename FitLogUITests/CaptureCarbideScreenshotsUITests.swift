//
//  CaptureCarbideScreenshotsUITests.swift
//  FitLogUITests
//
//  On-demand Carbide v1.1 Simulator screenshots for the silent reel and App Store set.
//  Skipped unless CAPTURE_CARBIDE_SCREENSHOTS=1 is in the test runner environment.
//  xcodebuild forwards TEST_RUNNER_CAPTURE_CARBIDE_SCREENSHOTS=1 with the prefix stripped.
//

import XCTest

final class CaptureCarbideScreenshotsUITests: XCTestCase {

    private let screenshotFilenames = [
        "01-readiness.png",
        "02-active-workout.png",
        "03-history.png",
        "04-coach.png",
        "05-pr-share-card.png",
        "06-paywall.png"
    ]

    private var capturedNames: Set<String> = []

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(
            Self.isCaptureEnabled,
            "On-demand Carbide screenshot capture only"
        )
        XCUIDevice.shared.appearance = .dark
    }

    /// `xcodebuild test` injects `TEST_RUNNER_*` into the UI-test runner with the prefix removed.
    private static var isCaptureEnabled: Bool {
        let env = ProcessInfo.processInfo.environment
        return env["CAPTURE_CARBIDE_SCREENSHOTS"] == "1"
            || env["TEST_RUNNER_CAPTURE_CARBIDE_SCREENSHOTS"] == "1"
    }

    @MainActor
    func testCaptureCarbideV11Screenshots() throws {
        addUIInterruptionMonitor(withDescription: "System alerts") { alert in
            let deny = alert.buttons["Don't Allow"]
            if deny.exists {
                deny.tap()
                return true
            }
            let notNow = alert.buttons["Not Now"]
            if notNow.exists {
                notNow.tap()
                return true
            }
            let ok = alert.buttons["OK"]
            if ok.exists {
                ok.tap()
                return true
            }
            return false
        }

        var app = launchCarbideApp(persona: "premiumLifter")
        waitForPopulatedReadiness(in: app)
        dismissTransientChrome(in: app)
        capture("01-readiness.png", in: app)

        FitLogUITestSupport.tapTab("History", in: app)
        XCTAssertTrue(
            app.navigationBars["History"].waitForExistence(timeout: 10),
            "History tab should load"
        )
        settle()
        capture("03-history.png", in: app)

        FitLogUITestSupport.tapTab("Coach", in: app)
        XCTAssertTrue(
            app.navigationBars["Coach"].waitForExistence(timeout: 10),
            "Coach tab should load"
        )
        dismissCoachKeyboard(in: app)
        settle()
        capture("04-coach.png", in: app)

        FitLogUITestSupport.tapTab("Home", in: app)
        startPushAWorkout(in: app)
        logWorkingSets(in: app, count: 3, weight: "225", reps: "5")
        dismissKeyboard(in: app)
        waitForPROverlayToClear(in: app)
        settle()
        capture("02-active-workout.png", in: app)

        finishWorkoutAndOpenShareCard(in: app)
        enableShareCardReadinessIfAvailable(in: app)
        settle()
        capture("05-pr-share-card.png", in: app)
        dismissShareAndCompletion(in: app)

        app = openPaywallForScreenshot(from: app)
        settle(1.5)
        capture("06-paywall.png", in: app)

        for name in screenshotFilenames {
            XCTAssertTrue(
                capturedNames.contains(name),
                "Expected screenshot \(name) to be captured"
            )
        }
    }

    // MARK: - Launch

    @MainActor
    private func launchCarbideApp(persona: String) -> XCUIApplication {
        let app = XCUIApplication()
        FitLogUITestSupport.configure(app, persona: persona)
        app.launchArguments.append(contentsOf: ["-fitlog-ui-readiness-score", "88"])
        app.launchEnvironment["FITLOG_UI_READINESS_SCORE"] = "88"
        app.launch()
        XCTAssertTrue(
            app.tabBars.firstMatch.waitForExistence(timeout: 30),
            "Main tab bar should appear after Carbide screenshot launch"
        )
        FitLogUITestSupport.tapTab("Home", in: app)
        return app
    }

    // MARK: - Capture

    @MainActor
    private func capture(_ filename: String, in app: XCUIApplication) {
        dismissTransientChrome(in: app)
        if app.keyboards.firstMatch.exists {
            dismissKeyboard(in: app)
        }
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = filename
        attachment.lifetime = .keepAlways
        add(attachment)
        capturedNames.insert(filename)
    }

    // MARK: - Home / workout

    @MainActor
    private func waitForPopulatedReadiness(in app: XCUIApplication) {
        let populated = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS 'Readiness score 88'")
        ).firstMatch
        XCTAssertTrue(
            populated.waitForExistence(timeout: 20),
            "Home should show a populated Carbide readiness score of 88"
        )
        XCTAssertFalse(
            app.buttons["Connect Apple Health"].exists,
            "Connect Apple Health should stay hidden when the UI-test readiness override is on"
        )
        XCTAssertTrue(
            app.staticTexts["Push A"].waitForExistence(timeout: 8)
                || app.descendants(matching: .any)["fitlog.libraryWorkout.Push A"].waitForExistence(timeout: 4)
                || FitLogUITestSupport.control(app, identifier: "fitlog.startWorkout", label: "Start workout")
                    .waitForExistence(timeout: 4),
            "premiumLifter Home should show today's Push A workout or Start workout"
        )
    }

    @MainActor
    private func startPushAWorkout(in app: XCUIApplication) {
        let start = FitLogUITestSupport.control(app, identifier: "fitlog.startWorkout", label: "Start workout")
        XCTAssertTrue(start.waitForExistence(timeout: 8), "Start workout FAB should exist")
        start.tap()

        let recentPush = app.buttons["Push A"]
        if recentPush.waitForExistence(timeout: 8) {
            recentPush.tap()
        } else {
            let libraryPush = FitLogUITestSupport.libraryWorkout("Push A", in: app)
            XCTAssertTrue(libraryPush.waitForExistence(timeout: 6), "Push A should be startable")
            app.buttons["Cancel"].tap()
            libraryPush.tap()
        }

        if !app.buttons["Finish workout"].waitForExistence(timeout: 8) {
            let resume = app.descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS 'Push A' OR label CONTAINS 'workout in progress'")
            ).firstMatch
            if resume.waitForExistence(timeout: 4) {
                resume.tap()
            }
        }
        XCTAssertTrue(
            app.buttons["Finish workout"].waitForExistence(timeout: 12),
            "Active Push A logger should be on screen"
        )
    }

    @MainActor
    private func logWorkingSets(in app: XCUIApplication, count: Int, weight: String, reps: String) {
        for index in 0..<count {
            fillInlineDraft(in: app, weight: weight, reps: reps)
            let logSet = app.buttons.matching(
                NSPredicate(format: "label BEGINSWITH 'Log set'")
            ).firstMatch
            XCTAssertTrue(
                logSet.waitForExistence(timeout: 8),
                "Log set control should exist for set \(index + 1)"
            )
            if !logSet.isEnabled {
                fillInlineDraft(in: app, weight: weight, reps: reps)
            }
            XCTAssertTrue(logSet.isEnabled, "Log set should enable after weight and reps are entered")
            logSet.tap()
            settle(0.6)
        }
    }

    @MainActor
    private func fillInlineDraft(in app: XCUIApplication, weight: String, reps: String) {
        let weightField = app.textFields["Wt"].firstMatch
        if weightField.waitForExistence(timeout: 4) {
            replaceText(in: weightField, with: weight)
        }
        let repsField = app.textFields["Reps"].firstMatch
        if repsField.waitForExistence(timeout: 3) {
            replaceText(in: repsField, with: reps)
        }
        dismissKeyboard(in: app)
    }

    @MainActor
    private func replaceText(in field: XCUIElement, with value: String) {
        field.tap()
        if let current = field.value as? String, !current.isEmpty, current != field.placeholderValue {
            let deletes = String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count)
            field.typeText(deletes)
        }
        field.typeText(value)
    }

    @MainActor
    private func finishWorkoutAndOpenShareCard(in app: XCUIApplication) {
        let finish = app.buttons["Finish workout"]
        XCTAssertTrue(finish.waitForExistence(timeout: 8), "Finish workout should be available")
        finish.tap()

        let finishAnyway = app.buttons["Finish anyway"]
        if finishAnyway.waitForExistence(timeout: 3) {
            finishAnyway.tap()
        }
        let skipFinisher = app.buttons["Not now"]
        if skipFinisher.waitForExistence(timeout: 2) {
            skipFinisher.tap()
        } else if app.buttons["Skip"].waitForExistence(timeout: 1) {
            app.buttons["Skip"].tap()
        }

        XCTAssertTrue(
            app.navigationBars["Workout complete"].waitForExistence(timeout: 15),
            "Finishing Push A should show the workout completion summary"
        )
        waitForPROverlayToClear(in: app)

        let imageShare = app.buttons["Image"]
        XCTAssertTrue(imageShare.waitForExistence(timeout: 8), "Completion summary should offer Image share")
        imageShare.tap()
        XCTAssertTrue(
            app.navigationBars["Share workout"].waitForExistence(timeout: 10),
            "PR / workout share card sheet should open"
        )
    }

    @MainActor
    private func enableShareCardReadinessIfAvailable(in app: XCUIApplication) {
        let toggle = app.switches["Show Readiness"]
        if toggle.waitForExistence(timeout: 4), toggle.isEnabled {
            let value = toggle.value as? String
            if value == "0" || value == "Off" {
                toggle.tap()
            }
        }
    }

    @MainActor
    private func dismissShareAndCompletion(in app: XCUIApplication) {
        if app.buttons["Close"].waitForExistence(timeout: 4) {
            app.buttons["Close"].tap()
        }
        if app.buttons["Done"].waitForExistence(timeout: 6) {
            app.buttons["Done"].tap()
        }
        XCTAssertTrue(
            app.tabBars.firstMatch.waitForExistence(timeout: 10),
            "Dismissing the share card should return to the tab bar"
        )
    }

    // MARK: - Paywall

    @MainActor
    private func openPaywallForScreenshot(from app: XCUIApplication) -> XCUIApplication {
        FitLogUITestSupport.tapTab("More", in: app)
        let subscription = app.buttons["Subscription"]
        XCTAssertTrue(subscription.waitForExistence(timeout: 8), "More should list Subscription")
        subscription.tap()
        XCTAssertTrue(
            app.navigationBars["Subscription"].waitForExistence(timeout: 10),
            "Subscription settings should open"
        )

        let upgrade = app.buttons["Upgrade to Premium"]
        if upgrade.waitForExistence(timeout: 4) {
            upgrade.tap()
            waitForPaywall(in: app)
            return app
        }

        // premiumLifter already has Premium, so More → Subscription shows Active.
        // App Store frame 6 needs the shipping paywall with monthly/annual prices.
        app.terminate()
        let freeApp = launchCarbideApp(persona: "returningFree")
        FitLogUITestSupport.tapTab("More", in: freeApp)
        let freeSubscription = freeApp.buttons["Subscription"]
        XCTAssertTrue(freeSubscription.waitForExistence(timeout: 8))
        freeSubscription.tap()
        let freeUpgrade = freeApp.buttons["Upgrade to Premium"]
        XCTAssertTrue(
            freeUpgrade.waitForExistence(timeout: 10),
            "Free persona should offer Upgrade to Premium"
        )
        freeUpgrade.tap()
        waitForPaywall(in: freeApp)
        return freeApp
    }

    @MainActor
    private func waitForPaywall(in app: XCUIApplication) {
        let price = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS '$5.99' OR label CONTAINS '$49.99' OR label CONTAINS 'Premium'")
        ).firstMatch
        XCTAssertTrue(
            price.waitForExistence(timeout: 15)
                || app.buttons["Restore purchases"].waitForExistence(timeout: 4),
            "Paywall should show subscription options"
        )
    }

    // MARK: - Chrome

    @MainActor
    private func dismissTransientChrome(in app: XCUIApplication) {
        let skipTour = app.buttons["spotlight.skip"]
        if skipTour.exists {
            skipTour.tap()
        }
        dismissKeyboard(in: app)
    }

    @MainActor
    private func dismissKeyboard(in app: XCUIApplication) {
        guard app.keyboards.firstMatch.exists else { return }
        if app.toolbars.buttons["Done"].exists {
            app.toolbars.buttons["Done"].tap()
        } else if app.buttons["Done"].exists {
            app.buttons["Done"].tap()
        } else if app.navigationBars.firstMatch.exists {
            app.navigationBars.firstMatch.tap()
        }
        settle(0.3)
    }

    @MainActor
    private func dismissCoachKeyboard(in app: XCUIApplication) {
        if app.keyboards.firstMatch.exists {
            if app.buttons["Done"].exists {
                app.buttons["Done"].tap()
            } else {
                app.navigationBars["Coach"].tap()
            }
        }
    }

    @MainActor
    private func waitForPROverlayToClear(in app: XCUIApplication) {
        let trophy = app.images["trophy.fill"]
        if trophy.waitForExistence(timeout: 1.5) {
            settle(4.0)
        } else {
            settle(0.8)
        }
    }

    private func settle(_ seconds: TimeInterval = 1.0) {
        Thread.sleep(forTimeInterval: seconds)
    }
}

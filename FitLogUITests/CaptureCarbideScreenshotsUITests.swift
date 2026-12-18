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
        expandActiveWorkoutIfNeeded(in: app)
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

    /// Starts the seeded Push A session from the current Carbide Home UI.
    /// `fitlog.startWorkout` opens a picker whose Recent rows combine the name with
    /// last-done copy (`Push A, Last done today`). iOS 26 also exposes those rows as
    /// generic nodes, so an exact `"Push A"` button query misses them.
    @MainActor
    private func startPushAWorkout(in app: XCUIApplication) {
        if waitForActiveWorkoutLogger(in: app, timeout: 1) {
            return
        }

        let start = FitLogUITestSupport.control(app, identifier: "fitlog.startWorkout", label: "Start workout")
        XCTAssertTrue(start.waitForExistence(timeout: 8), "Start workout FAB should exist")
        start.tap()

        if waitForActiveWorkoutLogger(in: app, timeout: 3) {
            return
        }

        let startSheet = app.navigationBars["Start workout"]
        if startSheet.waitForExistence(timeout: 8) {
            if tapPushAChoice(in: app, timeout: 6, swipes: 2) {
                if waitForActiveWorkoutLogger(in: app, timeout: 12) {
                    return
                }
                if startFromPlanIfNeeded(in: app), waitForActiveWorkoutLogger(in: app, timeout: 12) {
                    return
                }
            }
            if app.buttons["Cancel"].waitForExistence(timeout: 2) {
                app.buttons["Cancel"].tap()
            }
        }

        // Home quick-start chips start immediately. Library rows open the plan instead.
        if tapPushAChoice(in: app, timeout: 3, swipes: 4) {
            if waitForActiveWorkoutLogger(in: app, timeout: 8) {
                return
            }
            if startFromPlanIfNeeded(in: app), waitForActiveWorkoutLogger(in: app, timeout: 12) {
                return
            }
        }

        let libraryPush = FitLogUITestSupport.libraryWorkout("Push A", in: app)
        XCTAssertTrue(libraryPush.waitForExistence(timeout: 6), "Push A should be startable from Home")
        tapElement(libraryPush)
        XCTAssertTrue(startFromPlanIfNeeded(in: app), "Push A plan should offer Start workout")
        XCTAssertTrue(
            waitForActiveWorkoutLogger(in: app, timeout: 12),
            "Active Push A logger should be on screen"
        )
    }

    @MainActor
    private func startFromPlanIfNeeded(in app: XCUIApplication) -> Bool {
        let planStart = FitLogUITestSupport.planStartWorkoutButton(app)
        guard planStart.waitForExistence(timeout: 6) else { return false }
        tapElement(planStart)
        return true
    }

    @MainActor
    private func tapPushAChoice(in app: XCUIApplication, timeout: TimeInterval, swipes: Int = 0) -> Bool {
        if let match = hittablePushAChoice(in: app, timeout: timeout) {
            tapElement(match)
            return true
        }
        for _ in 0..<swipes {
            app.swipeUp()
            if let match = hittablePushAChoice(in: app, timeout: 1) {
                tapElement(match)
                return true
            }
        }
        return false
    }

    @MainActor
    private func hittablePushAChoice(in app: XCUIApplication, timeout: TimeInterval) -> XCUIElement? {
        let query = pushAChoiceQuery(in: app)
        guard query.firstMatch.waitForExistence(timeout: timeout) else { return nil }
        let limit = min(query.count, 12)
        for index in 0..<limit {
            let element = query.element(boundBy: index)
            if element.exists, element.isHittable {
                return element
            }
        }
        return nil
    }

    @MainActor
    private func pushAChoiceQuery(in app: XCUIApplication) -> XCUIElementQuery {
        if app.navigationBars["Start workout"].exists {
            let sheet = app.sheets.containing(.navigationBar, identifier: "Start workout").firstMatch
            if sheet.exists {
                return sheet.descendants(matching: .any).matching(pushAChoicePredicate)
            }
        }
        return app.descendants(matching: .any).matching(pushAChoicePredicate)
    }

    private var pushAChoicePredicate: NSPredicate {
        NSPredicate(
            format: "label == %@ OR label BEGINSWITH %@ OR label BEGINSWITH %@",
            "Push A",
            "Push A,",
            "Push A "
        )
    }

    @MainActor
    @discardableResult
    private func waitForActiveWorkoutLogger(in app: XCUIApplication, timeout: TimeInterval) -> Bool {
        if app.buttons["Finish workout"].waitForExistence(timeout: timeout) {
            return true
        }
        if app.navigationBars["Current Workout"].waitForExistence(timeout: 1) {
            return app.buttons["Finish workout"].waitForExistence(timeout: 4)
                || app.navigationBars["Current Workout"].exists
        }
        let logSets = app.buttons["Log Sets"]
        if logSets.waitForExistence(timeout: 2) {
            logSets.tap()
            return app.buttons["Finish workout"].waitForExistence(timeout: 8)
                || app.navigationBars["Current Workout"].waitForExistence(timeout: 4)
        }
        let resume = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS[c] %@", "Workout in progress")
        ).firstMatch
        if resume.waitForExistence(timeout: 1) {
            tapElement(resume)
            if app.buttons["Log Sets"].waitForExistence(timeout: 2) {
                app.buttons["Log Sets"].tap()
            }
            return app.buttons["Finish workout"].waitForExistence(timeout: 8)
                || app.navigationBars["Current Workout"].waitForExistence(timeout: 4)
        }
        return false
    }

    @MainActor
    private func expandActiveWorkoutIfNeeded(in app: XCUIApplication) {
        if app.textFields["Wt"].firstMatch.exists || app.buttons["Finish workout"].exists {
            return
        }
        let logSets = app.buttons["Log Sets"]
        if logSets.exists {
            logSets.tap()
        } else {
            app.swipeUp()
        }
    }

    @MainActor
    private func tapElement(_ element: XCUIElement) {
        if element.isHittable {
            element.tap()
        } else {
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
    }

    @MainActor
    private func logWorkingSets(in app: XCUIApplication, count: Int, weight: String, reps: String) {
        for index in 0..<count {
            dismissPRBannerIfNeeded(in: app)
            fillInlineDraft(in: app, weight: weight, reps: reps)
            let logSet = app.buttons.matching(
                NSPredicate(format: "label BEGINSWITH 'Log set'")
            ).firstMatch
            if !logSet.waitForExistence(timeout: 4) {
                app.swipeUp()
            }
            XCTAssertTrue(
                logSet.waitForExistence(timeout: 8),
                "Log set control should exist for set \(index + 1)"
            )
            if !logSet.isEnabled {
                fillInlineDraft(in: app, weight: weight, reps: reps)
            }
            XCTAssertTrue(logSet.isEnabled, "Log set should enable after weight and reps are entered")
            tapElement(logSet)
            settle(0.6)
        }
    }

    @MainActor
    private func fillInlineDraft(in app: XCUIApplication, weight: String, reps: String) {
        let weightField = app.textFields["Wt"].firstMatch
        if !weightField.waitForExistence(timeout: 4) {
            app.swipeUp()
        }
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
        let skipFinisher = app.buttons["Skip cardio finisher"]
        if skipFinisher.waitForExistence(timeout: 2) {
            skipFinisher.tap()
        } else if app.buttons["Skip"].waitForExistence(timeout: 1) {
            app.buttons["Skip"].tap()
        } else if app.buttons["Not now"].waitForExistence(timeout: 1) {
            app.buttons["Not now"].tap()
        }

        XCTAssertTrue(
            app.navigationBars["Workout complete"].waitForExistence(timeout: 15),
            "Finishing Push A should show the workout completion summary"
        )
        waitForPROverlayToClear(in: app)

        let imageShare = app.buttons["Image"]
        XCTAssertTrue(imageShare.waitForExistence(timeout: 8), "Completion summary should offer Image share")
        tapElement(imageShare)
        XCTAssertTrue(
            app.navigationBars["Share workout"].waitForExistence(timeout: 10),
            "PR / workout share card sheet should open"
        )
    }

    @MainActor
    private func enableShareCardReadinessIfAvailable(in app: XCUIApplication) {
        let toggle = app.switches.matching(
            NSPredicate(format: "label CONTAINS 'Show Readiness'")
        ).firstMatch
        if !toggle.waitForExistence(timeout: 3) {
            app.swipeUp()
        }
        if toggle.waitForExistence(timeout: 4), toggle.isEnabled {
            let value = toggle.value as? String
            if value == "0" || value == "Off" {
                tapElement(toggle)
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
        let subscription = moreSubscriptionRow(in: app)
        XCTAssertTrue(subscription.waitForExistence(timeout: 8), "More should list Subscription")
        tapElement(subscription)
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
        let freeSubscription = moreSubscriptionRow(in: freeApp)
        XCTAssertTrue(freeSubscription.waitForExistence(timeout: 8), "More should list Subscription")
        tapElement(freeSubscription)
        let freeUpgrade = freeApp.buttons["Upgrade to Premium"]
        XCTAssertTrue(
            freeUpgrade.waitForExistence(timeout: 10),
            "Free persona should offer Upgrade to Premium"
        )
        tapElement(freeUpgrade)
        waitForPaywall(in: freeApp)
        return freeApp
    }

    @MainActor
    private func moreSubscriptionRow(in app: XCUIApplication) -> XCUIElement {
        let button = app.buttons["Subscription"]
        if button.waitForExistence(timeout: 4) {
            return button
        }
        return app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@ OR label BEGINSWITH %@", "Subscription", "Subscription,")
        ).firstMatch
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
    private func dismissPRBannerIfNeeded(in app: XCUIApplication) {
        let dismissPR = app.buttons["Dismiss PR notification"]
        if dismissPR.exists, dismissPR.isHittable {
            dismissPR.tap()
        }
    }

    @MainActor
    private func waitForPROverlayToClear(in app: XCUIApplication) {
        dismissPRBannerIfNeeded(in: app)
        let trophy = app.images["trophy.fill"]
        if trophy.waitForExistence(timeout: 1.5) {
            settle(4.0)
        } else {
            settle(0.8)
        }
        dismissPRBannerIfNeeded(in: app)
    }

    private func settle(_ seconds: TimeInterval = 1.0) {
        Thread.sleep(forTimeInterval: seconds)
    }
}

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
        dismissSkipReasonSheetIfNeeded(in: app)
        dismissEaseBackInOfferIfNeeded(in: app)
        scrollHomeToTop(in: app)
        assertPopulatedHomeHero(in: app)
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
        waitForSeededCoachConversation(in: app)
        dismissCoachKeyboard(in: app)
        settle()
        capture("04-coach.png", in: app)

        FitLogUITestSupport.tapTab("Home", in: app)
        dismissEaseBackInOfferIfNeeded(in: app)
        startPushAWorkout(in: app)
        dismissSkipReasonSheetIfNeeded(in: app)
        logWorkingSets(in: app, count: 3, weight: "225", reps: "5")
        waitForPROverlayToClear(in: app)
        skipRestTimerIfNeeded(in: app)
        waitForLoggedSet(
            in: app,
            summary: "225 lb × 5 reps",
            exercise: "Barbell Bench Press",
            workSets: 3,
            sessionSets: 3
        )
        focusExercise(named: "Incline Dumbbell Press", in: app)
        logWorkingSets(in: app, count: 2, weight: "85", reps: "8")
        waitForPROverlayToClear(in: app)
        skipRestTimerIfNeeded(in: app)
        waitForLoggedSet(
            in: app,
            summary: "85 lb × 8 reps",
            exercise: "Incline Dumbbell Press",
            workSets: 2,
            sessionSets: 5
        )
        prepareBenchPressScreenshot(in: app)
        capture("02-active-workout.png", in: app)

        finishWorkoutAndOpenShareCard(in: app)
        enableShareCardReadinessIfAvailable(in: app)
        ensureShareCardVisible(in: app)
        waitForShareCardPreview(in: app)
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
        app.launchArguments.append("-fitlog-ui-carbide-screenshots")
        app.launchEnvironment["FITLOG_UI_CARBIDE_SCREENSHOTS"] = "1"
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
        let readinessStrip = FitLogUITestSupport.reveal(
            in: app,
            predicate: NSPredicate(format: "label CONTAINS %@", "Readiness score 88")
        )
        XCTAssertTrue(
            readinessStrip.waitForExistence(timeout: 20),
            "Home should show a populated Carbide readiness score of 88"
        )
        XCTAssertFalse(
            app.buttons["Connect Apple Health"].exists,
            "Connect Apple Health should stay hidden when the UI-test readiness override is on"
        )
        XCTAssertFalse(
            app.staticTexts["UI test readiness"].exists,
            "Home should not show the UI-test readiness placeholder subtitle"
        )
        if !FitLogUITestSupport.isSafelyHittable(readinessStrip, in: app) {
            app.swipeUp()
        }
        if FitLogUITestSupport.isSafelyHittable(readinessStrip, in: app) {
            readinessStrip.tap()
        } else if FitLogUITestSupport.hasOnScreenFrame(readinessStrip, in: app) {
            readinessStrip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        } else {
            XCTFail("Readiness strip never presented a tappable on-screen frame")
        }
        XCTAssertTrue(
            app.navigationBars["Readiness"].waitForExistence(timeout: 8),
            "Tapping the Home readiness strip should open readiness details"
        )
        XCTAssertTrue(
            metricTileExists(in: app, title: "HRV", value: "74 ms"),
            "Readiness details should show seeded HRV 74 ms"
        )
        XCTAssertTrue(
            metricTileExists(in: app, title: "SLEEP", value: "7h 48m")
                || metricTileExists(in: app, title: "Sleep", value: "7h 48m"),
            "Readiness details should show seeded sleep 7h 48m"
        )
        XCTAssertTrue(
            metricTileExists(in: app, title: "RHR", value: "51 bpm"),
            "Readiness details should show seeded RHR 51 bpm"
        )
        if app.navigationBars["Readiness"].buttons["Home"].waitForExistence(timeout: 2) {
            app.navigationBars["Readiness"].buttons["Home"].tap()
        } else {
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
        XCTAssertTrue(
            app.staticTexts["Push A"].waitForExistence(timeout: 8)
                || FitLogUITestSupport.identifiedElement(app, identifier: "fitlog.libraryWorkout.Push A")
                    .waitForExistence(timeout: 4)
                || FitLogUITestSupport.identifiedElement(app, identifier: "fitlog.home.todayStart")
                    .waitForExistence(timeout: 4),
            "premiumLifter Home should show today's Push A workout or the today Start CTA"
        )
    }

    /// Hero Home must be unscrolled, scheduled, and free of setup prompts / zeroed progress.
    @MainActor
    private func assertPopulatedHomeHero(in app: XCUIApplication) {
        XCTAssertTrue(
            FitLogUITestSupport.todayHero(in: app).waitForExistence(timeout: 8)
                || app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "TODAY ·")).firstMatch
                    .waitForExistence(timeout: 2),
            "01-readiness should show the today hero at the top of Home"
        )
        XCTAssertFalse(
            app.staticTexts["Assign workouts to your week"].exists,
            "01-readiness should not show the assign-week setup prompt"
        )
        XCTAssertFalse(
            app.staticTexts["Build your program"].exists,
            "01-readiness should not show the build-program setup prompt"
        )
        let workoutsHeader = app.staticTexts["Your workouts"]
        let swipeHint = app.staticTexts["Swipe right on a row to start quickly."]
        if workoutsHeader.exists, swipeHint.exists,
           FitLogUITestSupport.hasOnScreenFrame(workoutsHeader, in: app),
           FitLogUITestSupport.hasOnScreenFrame(swipeHint, in: app) {
            XCTAssertGreaterThan(
                swipeHint.frame.minY,
                workoutsHeader.frame.maxY - 1,
                "Swipe hint must sit below Your workouts, not on top of the header"
            )
        }
    }

    @MainActor
    private func scrollHomeToTop(in app: XCUIApplication) {
        FitLogUITestSupport.tapTab("Home", in: app)
        for _ in 0..<4 {
            let todayHero = FitLogUITestSupport.todayHero(in: app)
            if todayHero.exists, FitLogUITestSupport.hasOnScreenFrame(todayHero, in: app) {
                return
            }
            app.swipeDown()
            settle(0.25)
        }
    }

    @MainActor
    private func metricTileExists(in app: XCUIApplication, title: String, value: String) -> Bool {
        let combined = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", title, value)
        ).firstMatch
        if combined.waitForExistence(timeout: 4) {
            return true
        }
        return app.staticTexts[value].waitForExistence(timeout: 2)
    }

    @MainActor
    private func waitForSeededCoachConversation(in app: XCUIApplication) {
        let userTurn = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "Should I push for 230 next Push A")
        ).firstMatch
        XCTAssertTrue(
            userTurn.waitForExistence(timeout: 10),
            "Coach screenshot should show the seeded user question"
        )
        let coachTurn = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "Hold 225 lb for one more Push A")
        ).firstMatch
        XCTAssertTrue(
            coachTurn.waitForExistence(timeout: 6),
            "Coach screenshot should show the seeded Coach reply"
        )
        XCTAssertFalse(
            app.staticTexts["Your training coach"].exists,
            "Coach screenshot should not capture the empty chat state"
        )
        let action = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "Review Push A")
        ).firstMatch
        XCTAssertTrue(
            action.waitForExistence(timeout: 4),
            "Coach screenshot should show the seeded action card"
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

        FitLogUITestSupport.startLibraryWorkoutFromHome("Push A", in: app)
        if waitForActiveWorkoutLogger(in: app, timeout: 12) {
            return
        }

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
        if finishWorkoutExists(in: app, timeout: timeout) {
            return true
        }
        if app.buttons["Finish workout"].firstMatch.waitForExistence(timeout: 1)
            || app.descendants(matching: .any)["fitlog.workout.header"].firstMatch.exists {
            return finishWorkoutExists(in: app, timeout: 4)
                || app.buttons["Finish workout"].firstMatch.exists
        }
        let logSets = app.buttons["Log Sets"].firstMatch
        if logSets.waitForExistence(timeout: 2) {
            tapElement(logSets)
            return finishWorkoutExists(in: app, timeout: 8)
                || app.buttons["Finish workout"].firstMatch.waitForExistence(timeout: 4)
        }
        let resume = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS[c] %@", "Workout in progress")
        ).firstMatch
        if resume.waitForExistence(timeout: 1) {
            tapElement(resume)
            if app.buttons["Log Sets"].firstMatch.waitForExistence(timeout: 2) {
                tapElement(app.buttons["Log Sets"].firstMatch)
            }
            return finishWorkoutExists(in: app, timeout: 8)
                || app.buttons["Finish workout"].firstMatch.waitForExistence(timeout: 4)
        }
        return false
    }

    @MainActor
    private func finishWorkoutExists(in app: XCUIApplication, timeout: TimeInterval) -> Bool {
        app.descendants(matching: .any)["fitlog.workout.finish"].firstMatch.waitForExistence(timeout: timeout)
            || app.buttons["Finish workout"].firstMatch.waitForExistence(timeout: 1)
    }

    @MainActor
    private func expandActiveWorkoutIfNeeded(in app: XCUIApplication) {
        if app.textFields["Wt"].firstMatch.exists || app.buttons["Finish workout"].firstMatch.exists {
            return
        }
        let logSets = app.buttons["Log Sets"].firstMatch
        if logSets.exists {
            tapElement(logSets)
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

    /// Taps the first hittable match. Prefer typed queries so share / paywall
    /// steps do not walk the full accessibility tree.
    @MainActor
    @discardableResult
    private func tapFirstHittableIfPresent(
        in app: XCUIApplication,
        matching predicate: NSPredicate,
        timeout: TimeInterval
    ) -> Bool {
        let start = Date()
        while Date().timeIntervalSince(start) < timeout {
            if tapFirstHittable(in: app.buttons.matching(predicate), app: app) {
                return true
            }
            if tapFirstHittable(in: app.cells.matching(predicate), app: app) {
                return true
            }
            if tapFirstHittable(in: app.staticTexts.matching(predicate), app: app) {
                return true
            }
            if tapFirstHittable(in: app.otherElements.matching(predicate), app: app) {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        return false
    }

    @MainActor
    private func tapFirstHittable(in query: XCUIElementQuery, app: XCUIApplication) -> Bool {
        let limit = min(query.count, 8)
        for index in 0..<limit {
            let element = query.element(boundBy: index)
            if FitLogUITestSupport.isSafelyHittable(element, in: app) {
                element.tap()
                return true
            }
        }
        return false
    }

    @MainActor
    private func logWorkingSets(in app: XCUIApplication, count: Int, weight: String, reps: String) {
        for index in 0..<count {
            dismissPRBannerIfNeeded(in: app)
            skipRestTimerIfNeeded(in: app)
            dismissSkipReasonSheetIfNeeded(in: app)
            fillInlineDraft(in: app, weight: weight, reps: reps)
            var logSet = hittableLogSetButton(in: app)
            if !logSet.waitForExistence(timeout: 4) {
                scrollWorkoutLogger(in: app, revealBelow: true)
                logSet = hittableLogSetButton(in: app)
            }
            XCTAssertTrue(
                logSet.waitForExistence(timeout: 8),
                "Log set control should exist for set \(index + 1)"
            )
            if !FitLogUITestSupport.isSafelyHittable(logSet, in: app) {
                scrollWorkoutLogger(in: app, revealBelow: true)
                logSet = hittableLogSetButton(in: app)
            }
            if !logSet.isEnabled {
                fillInlineDraft(in: app, weight: weight, reps: reps)
                logSet = hittableLogSetButton(in: app)
            }
            XCTAssertTrue(logSet.isEnabled, "Log set should enable after weight and reps are entered")
            tapElement(logSet)
            settle(0.6)
            skipRestTimerIfNeeded(in: app, waitForAppearance: true)
        }
    }

    @MainActor
    private func fillInlineDraft(in app: XCUIApplication, weight: String, reps: String) {
        skipRestTimerIfNeeded(in: app)
        var weightField = hittableDraftField(in: app, placeholder: "Wt")
        if !weightField.waitForExistence(timeout: 4) {
            scrollWorkoutLogger(in: app, revealBelow: true)
            weightField = hittableDraftField(in: app, placeholder: "Wt")
        }
        if weightField.exists, !FitLogUITestSupport.isSafelyHittable(weightField, in: app) {
            scrollWorkoutLogger(in: app, revealBelow: true)
            weightField = hittableDraftField(in: app, placeholder: "Wt")
        }
        XCTAssertTrue(weightField.waitForExistence(timeout: 4), "Weight field should exist")
        replaceText(in: weightField, with: weight)
        XCTAssertTrue(
            fieldShows(weightField, value: weight),
            "Weight field should show \(weight) before logging, not a concatenated clamp value"
        )
        let repsField = hittableDraftField(in: app, placeholder: "Reps")
        XCTAssertTrue(repsField.waitForExistence(timeout: 3), "Reps field should exist")
        replaceText(in: repsField, with: reps)
        XCTAssertTrue(
            fieldShows(repsField, value: reps),
            "Reps field should show \(reps) before logging"
        )
        dismissKeyboard(in: app)
    }

    /// Prefer the on-screen draft field. iOS 26 can keep an off-screen exercise's
    /// `Wt` / `Reps` field in the tree, so `firstMatch` is not always the focused logger row.
    @MainActor
    private func hittableDraftField(in app: XCUIApplication, placeholder: String) -> XCUIElement {
        let query = app.textFields.matching(
            NSPredicate(format: "placeholderValue == %@ OR label == %@", placeholder, placeholder)
        )
        let limit = min(query.count, 8)
        for index in 0..<limit {
            let element = query.element(boundBy: index)
            if FitLogUITestSupport.isSafelyHittable(element, in: app) {
                return element
            }
        }
        return query.firstMatch
    }

    @MainActor
    private func hittableLogSetButton(in app: XCUIApplication) -> XCUIElement {
        let query = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Log set'")
        )
        let limit = min(query.count, 8)
        for index in 0..<limit {
            let element = query.element(boundBy: index)
            if FitLogUITestSupport.isSafelyHittable(element, in: app) {
                return element
            }
        }
        return query.firstMatch
    }

    /// Clears any prefilled last-session load before typing. After a set is logged the
    /// next draft is prefilled with that same load (`85` after Incline `85 lb × 8`), so
    /// an already-correct field must short-circuit. Focus the pill at center, wait for
    /// keyboard focus, then Select All / delete so `typeText` never runs unfocused.
    @MainActor
    private func replaceText(in field: XCUIElement, with value: String) {
        if fieldShows(field, value: value) {
            return
        }
        let app = XCUIApplication()
        for _ in 0..<4 {
            guard FitLogUITestSupport.focusNumericField(field, in: app) else {
                continue
            }
            if fieldShows(field, value: value) {
                return
            }
            FitLogUITestSupport.clearFocusedNumericField(field, in: app)
            if fieldHasEditableText(field) {
                FitLogUITestSupport.clearFocusedNumericField(field, in: app)
            }
            guard FitLogUITestSupport.focusNumericField(field, in: app) else {
                continue
            }
            field.typeText(value)
            if fieldShows(field, value: value) {
                return
            }
        }
        XCTAssertTrue(
            fieldShows(field, value: value),
            "Failed to replace field text with \(value); field showed '\(normalizedFieldValue(field))'"
        )
    }

    private func fieldHasEditableText(_ field: XCUIElement) -> Bool {
        !normalizedFieldValue(field).isEmpty
    }

    private func fieldShows(_ field: XCUIElement, value: String) -> Bool {
        normalizedFieldValue(field) == normalizedNumericText(value)
    }

    /// Empty fields often expose the placeholder (`Wt` / `Reps`) as `value`.
    /// Whole-number loads format as `85`, but normalize `85.0` if a field ever shows it.
    private func normalizedFieldValue(_ field: XCUIElement) -> String {
        let current = ((field.value as? String) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let placeholder = (field.placeholderValue ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if current.isEmpty || current == placeholder {
            return ""
        }
        return normalizedNumericText(current)
    }

    private func normalizedNumericText(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let number = Double(trimmed) else { return trimmed }
        if number == floor(number) {
            return String(Int(number))
        }
        return trimmed
    }

    /// Confirm logged work from the always-visible pill / header. iOS 26 Lists
    /// drop off-screen set rows, and a `label CONTAINS` scan of the live logger
    /// (elapsed clock + rest timer) can stall XCTest until the query times out.
    @MainActor
    private func waitForLoggedSet(
        in app: XCUIApplication,
        summary: String,
        exercise: String,
        workSets: Int,
        sessionSets: Int
    ) {
        skipRestTimerIfNeeded(in: app, waitForAppearance: true)
        if loggedProgressVisible(
            in: app,
            summary: summary,
            exercise: exercise,
            workSets: workSets,
            sessionSets: sessionSets
        ) {
            return
        }
        // Skipping rest after a completed exercise can advance the logger.
        // Re-select the exercise so its pill and set progress are on screen.
        // Off-screen pills can keep a stale selected trait, so this must tap
        // through instead of trusting `isSelected` alone.
        focusExercise(named: exercise, in: app)
        skipRestTimerIfNeeded(in: app)
        XCTAssertTrue(
            loggedProgressVisible(
                in: app,
                summary: summary,
                exercise: exercise,
                workSets: workSets,
                sessionSets: sessionSets
            ),
            "Active workout should show \(workSets) logged \(exercise) sets (\(summary))"
        )
    }

    @MainActor
    private func loggedProgressVisible(
        in app: XCUIApplication,
        summary: String,
        exercise: String,
        workSets: Int,
        sessionSets: Int
    ) -> Bool {
        // Pill labels stay in the tree after the logger leaves that exercise, so
        // progress only counts when the named lift is actually focused.
        guard focusedExerciseVisible(named: exercise, in: app) else { return false }
        if workSetProgressVisible(in: app, exercise: exercise, workSets: workSets) {
            return true
        }
        if sessionSetCountVisible(in: app, count: sessionSets),
           loggedSetButtonExists(in: app, summary: summary) {
            return true
        }
        return sessionSetCountVisible(in: app, count: sessionSets)
            && workSetDotLogged(in: app, workSets: workSets)
    }

    /// `02-active-workout` must show Exercise 1 with the logged `225 × 5` bench
    /// sets. After Incline is logged, an off-screen Bench pill can still report
    /// selected, so capture waits until the logger chrome itself is on Bench.
    @MainActor
    private func prepareBenchPressScreenshot(in app: XCUIApplication) {
        focusExercise(named: "Barbell Bench Press", in: app)
        skipRestTimerIfNeeded(in: app)
        waitForLoggedSet(
            in: app,
            summary: "225 lb × 5 reps",
            exercise: "Barbell Bench Press",
            workSets: 3,
            sessionSets: 5
        )
        XCTAssertFalse(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "1100 lb")).firstMatch.exists
                || app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "1100 lb")).firstMatch.exists,
            "Active workout should not show the 1100 lb clamp placeholder"
        )
        dismissKeyboard(in: app)
        waitForPROverlayToClear(in: app)
        expandActiveWorkoutIfNeeded(in: app)
        skipRestTimerIfNeeded(in: app)
        if !focusedExerciseVisible(named: "Barbell Bench Press", in: app) {
            focusExercise(named: "Barbell Bench Press", in: app)
        }
        XCTAssertTrue(
            revealLoggedSetIfNeeded(in: app, summary: "225 lb × 5 reps"),
            "Active workout screenshot should show logged Barbell Bench Press sets (225 lb × 5 reps)"
        )
        revealFocusedExerciseChromeIfNeeded(named: "Barbell Bench Press", in: app)
        if !loggedSetButtonOnScreen(in: app, summary: "225 lb × 5 reps") {
            XCTAssertTrue(
                revealLoggedSetIfNeeded(in: app, summary: "225 lb × 5 reps"),
                "Active workout screenshot should show logged Barbell Bench Press sets (225 lb × 5 reps)"
            )
        }
        XCTAssertTrue(
            loggedSetButtonOnScreen(in: app, summary: "225 lb × 5 reps"),
            "02-active-workout should show Barbell Bench Press 225 lb × 5 reps"
        )
        XCTAssertTrue(
            focusedExerciseVisible(named: "Barbell Bench Press", in: app),
            "02-active-workout should be focused on Barbell Bench Press"
        )
        XCTAssertTrue(
            focusedExerciseNavVisible(named: "Barbell Bench Press", in: app)
                || selectedExercisePillExists(named: "Barbell Bench Press", in: app),
            "02-active-workout should show Barbell Bench Press in the logger chrome"
        )
        XCTAssertFalse(
            focusedExerciseNavVisible(named: "Incline Dumbbell Press", in: app),
            "02-active-workout should not still be on Incline Dumbbell Press"
        )
        XCTAssertFalse(
            app.keyboards.firstMatch.exists,
            "Active workout screenshot should not include the keyboard"
        )
        settle()
        XCTAssertTrue(
            focusedExerciseVisible(named: "Barbell Bench Press", in: app),
            "Barbell Bench Press should stay focused through the screenshot settle"
        )
    }

    /// Bring a logged-set row on screen for `02-active-workout` without the
    /// multi-swipe retry loop that previously hung after a CollectionView swipe.
    /// Logged sets sit below the entry row, so scroll down first. Swipe up only
    /// when the logger has already moved off the top.
    @MainActor
    @discardableResult
    private func revealLoggedSetIfNeeded(in app: XCUIApplication, summary: String) -> Bool {
        skipRestTimerIfNeeded(in: app)
        if loggedSetButtonOnScreen(in: app, summary: summary) {
            return true
        }
        scrollWorkoutLogger(in: app, revealBelow: true)
        if loggedSetButtonOnScreen(in: app, summary: summary) {
            return true
        }
        scrollWorkoutLogger(in: app, revealBelow: false)
        return loggedSetButtonOnScreen(in: app, summary: summary)
    }

    /// Logged strength rows are buttons labeled `Set N, 225 lb × 5 reps`.
    /// Query buttons / static texts only — never `descendants(matching: .any)`.
    @MainActor
    private func loggedSetButtonExists(in app: XCUIApplication, summary: String) -> Bool {
        let predicate = NSPredicate(format: "label CONTAINS %@", summary)
        if app.buttons.matching(predicate).firstMatch.exists {
            return true
        }
        return app.staticTexts.matching(predicate).firstMatch.exists
    }

    @MainActor
    private func loggedSetButtonOnScreen(in app: XCUIApplication, summary: String) -> Bool {
        let predicate = NSPredicate(format: "label CONTAINS %@", summary)
        if onScreenMatchExists(in: app.buttons.matching(predicate), in: app) {
            return true
        }
        return onScreenMatchExists(in: app.staticTexts.matching(predicate), in: app)
    }

    @MainActor
    private func workSetProgressVisible(in app: XCUIApplication, exercise: String, workSets: Int) -> Bool {
        let abbreviated = abbreviatedExerciseName(exercise)
        let predicate = NSPredicate(
            format: "(label CONTAINS[c] %@ OR label CONTAINS[c] %@) AND label CONTAINS %@ AND label CONTAINS[c] %@",
            exercise,
            abbreviated,
            "\(workSets) of",
            "work sets"
        )
        let query = app.buttons.matching(predicate)
        let limit = min(query.count, 12)
        for index in 0..<limit {
            let pill = query.element(boundBy: index)
            if pill.exists,
               FitLogUITestSupport.hasOnScreenFrame(pill, in: app),
               pill.isSelected {
                return true
            }
        }
        return app.staticTexts.matching(
            NSPredicate(
                format: "label CONTAINS %@ AND label CONTAINS[c] %@",
                "\(workSets) of",
                "work sets"
            )
        ).firstMatch.exists && focusedExerciseVisible(named: exercise, in: app)
    }

    @MainActor
    private func sessionSetCountVisible(in app: XCUIApplication, count: Int) -> Bool {
        let token = count == 1 ? "1 set" : "\(count) sets"
        if app.staticTexts[token].exists {
            return true
        }
        // Compact chrome folds "N sets" into the details button value.
        let header = app.buttons.matching(
            NSPredicate(
                format: "label == %@ OR label == %@",
                "Expand session details",
                "Collapse session details"
            )
        ).firstMatch
        guard header.exists else { return false }
        let value = (header.value as? String) ?? ""
        return value.contains(token)
    }

    @MainActor
    private func workSetDotLogged(in app: XCUIApplication, workSets: Int) -> Bool {
        app.otherElements["Work set \(workSets) logged"].exists
            || app.images["Work set \(workSets) logged"].exists
    }

    /// Swipes the workout List, not the horizontal exercise-pill strip.
    /// Skip rest first so the 1 Hz countdown cannot block XCTest quiescence.
    /// A swipe-down while the calm logger is already at the top drags the
    /// workout sheet instead of scrolling, and iOS 26 XCTest then hangs.
    @MainActor
    private func scrollWorkoutLogger(in app: XCUIApplication, revealBelow: Bool) {
        skipRestTimerIfNeeded(in: app)
        if !revealBelow, workoutLoggerIsAtTop(in: app) {
            return
        }
        let list = workoutLoggerList(in: app)
        guard list.elementType != .application,
              list.identifier != "fitlog.workout.exercisePillStrip" else { return }
        if revealBelow {
            list.swipeUp()
        } else {
            list.swipeDown()
        }
        settle(0.35)
    }

    /// True when the logger's top chrome is still on screen, so a downward
    /// swipe would pull the sheet rather than scroll the list.
    @MainActor
    private func workoutLoggerIsAtTop(in app: XCUIApplication) -> Bool {
        let complete = app.buttons["fitlog.workout.inline.complete"].firstMatch
        if complete.exists, FitLogUITestSupport.hasOnScreenFrame(complete, in: app) {
            return true
        }
        let sets = app.staticTexts["Sets"].firstMatch
        if sets.exists, FitLogUITestSupport.hasOnScreenFrame(sets, in: app) {
            return true
        }
        let loggedSegments = app.staticTexts["Logged segments"].firstMatch
        return loggedSegments.exists && FitLogUITestSupport.hasOnScreenFrame(loggedSegments, in: app)
    }

    /// Prefer the vertical logger list. On iOS 26 the horizontal pill strip can
    /// also appear as a CollectionView, and `firstMatch` may swipe that strip
    /// or start a sheet drag instead of scrolling the sets.
    @MainActor
    private func workoutLoggerList(in app: XCUIApplication) -> XCUIElement {
        for query in [app.collectionViews, app.tables, app.scrollViews] {
            let limit = min(query.count, 6)
            for index in 0..<limit {
                let list = query.element(boundBy: index)
                if loggerListContainsMarker(list) {
                    return list
                }
            }
        }
        if app.tables.firstMatch.exists {
            return app.tables.firstMatch
        }
        return app
    }

    /// Markers that stay in the logger after the list scrolls: logged-set rows,
    /// the focused-exercise nav, and the weight field's spoken label.
    @MainActor
    private func loggerListContainsMarker(_ list: XCUIElement) -> Bool {
        if list.buttons["fitlog.workout.inline.complete"].exists {
            return true
        }
        if list.staticTexts["Sets"].exists || list.staticTexts["Logged segments"].exists {
            return true
        }
        let weight = list.textFields.matching(
            NSPredicate(format: "placeholderValue == %@ OR label BEGINSWITH %@", "Wt", "Weight")
        ).firstMatch
        if weight.exists {
            return true
        }
        let loggedSet = list.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Set ")
        ).firstMatch
        if loggedSet.exists {
            return true
        }
        return list.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "Exercise ")
        ).firstMatch.exists
    }

    @MainActor
    private func skipRestButton(in app: XCUIApplication) -> XCUIElement {
        let identified = app.buttons["fitlog.workout.skipRest"].firstMatch
        if identified.exists {
            return identified
        }
        return app.buttons["Skip rest"].firstMatch
    }

    @MainActor
    private func skipRestTimerIfNeeded(in app: XCUIApplication, waitForAppearance: Bool = false) {
        var skip = skipRestButton(in: app)
        if waitForAppearance, !skip.exists {
            settle(0.5)
            skip = skipRestButton(in: app)
        }
        guard skip.exists else { return }
        if FitLogUITestSupport.isSafelyHittable(skip, in: app) {
            tapElement(skip)
        } else if FitLogUITestSupport.hasOnScreenFrame(skip, in: app) {
            skip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        } else {
            return
        }
        XCTAssertTrue(
            skip.waitForNonExistence(timeout: 3),
            "Skip rest should end the countdown so the logger can scroll"
        )
        settle(0.3)
    }

    /// Pill buttons abbreviate names longer than 14 characters (`Incline Dumb…`,
    /// `Barbell Benc…`) and include `work sets`. Swap / Skip / Repeat use the
    /// full exercise name, so matching those action labels would leave the logger.
    @MainActor
    private func focusExercise(named name: String, in app: XCUIApplication) {
        if focusedExerciseVisible(named: name, in: app) {
            return
        }
        let predicate = exercisePillPredicate(for: name)
        skipRestTimerIfNeeded(in: app)
        // Tap a visible pill, then scroll the pinned horizontal strip. Never
        // swipe the vertical logger here: at the top of the calm list that
        // gesture drags the workout sheet and hangs XCTest on iOS 26.
        if tapHittableExercisePill(matching: predicate, in: app),
           waitForFocusedExercise(named: name, in: app) {
            return
        }
        revealExercisePill(matching: predicate, in: app)
        if tapHittableExercisePill(matching: predicate, in: app),
           waitForFocusedExercise(named: name, in: app) {
            return
        }
        if stepThroughExercises(named: name, button: "Previous exercise", in: app) {
            return
        }
        if stepThroughExercises(named: name, button: "Next exercise", in: app) {
            return
        }
        XCTAssertTrue(
            focusedExerciseVisible(named: name, in: app),
            "Should focus exercise \(name)"
        )
    }

    @MainActor
    private func tapHittableExercisePill(matching predicate: NSPredicate, in app: XCUIApplication) -> Bool {
        tapFirstHittableIfPresent(in: app, matching: predicate, timeout: 3)
    }

    /// The pill strip centers the current exercise, so Bench can sit off-screen
    /// after Incline is selected. Swipe the strip until the target pill is hittable.
    @MainActor
    private func revealExercisePill(matching predicate: NSPredicate, in app: XCUIApplication) {
        for _ in 0..<4 {
            if hittableExercisePillExists(matching: predicate, in: app) {
                return
            }
            swipeExercisePillStrip(in: app, revealEarlier: true)
        }
        for _ in 0..<4 {
            if hittableExercisePillExists(matching: predicate, in: app) {
                return
            }
            swipeExercisePillStrip(in: app, revealEarlier: false)
        }
    }

    @MainActor
    private func hittableExercisePillExists(matching predicate: NSPredicate, in app: XCUIApplication) -> Bool {
        let query = app.buttons.matching(predicate)
        let limit = min(query.count, 12)
        for index in 0..<limit {
            let element = query.element(boundBy: index)
            if FitLogUITestSupport.isSafelyHittable(element, in: app) {
                return true
            }
        }
        return false
    }

    @MainActor
    private func swipeExercisePillStrip(in app: XCUIApplication, revealEarlier: Bool) {
        let identified = exercisePillStrip(in: app)
        if identified.exists, FitLogUITestSupport.hasOnScreenFrame(identified, in: app) {
            swipePillStrip(identified, revealEarlier: revealEarlier)
            return
        }
        let workSetPill = app.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "work sets")
        ).firstMatch
        let strips = app.scrollViews
        let limit = min(strips.count, 6)
        for index in 0..<limit {
            let strip = strips.element(boundBy: index)
            guard strip.exists,
                  strip.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "work sets")).firstMatch.exists
            else { continue }
            swipePillStrip(strip, revealEarlier: revealEarlier)
            return
        }
        if workSetPill.exists, FitLogUITestSupport.hasOnScreenFrame(workSetPill, in: app) {
            swipePillStrip(workSetPill, revealEarlier: revealEarlier)
        }
    }

    @MainActor
    private func exercisePillStrip(in app: XCUIApplication) -> XCUIElement {
        let scroll = app.scrollViews["fitlog.workout.exercisePillStrip"].firstMatch
        if scroll.exists {
            return scroll
        }
        return app.otherElements["fitlog.workout.exercisePillStrip"].firstMatch
    }

    @MainActor
    private func swipePillStrip(_ strip: XCUIElement, revealEarlier: Bool) {
        if revealEarlier {
            strip.swipeRight()
        } else {
            strip.swipeLeft()
        }
        settle(0.3)
    }

    @MainActor
    private func waitForFocusedExercise(named name: String, in app: XCUIApplication) -> Bool {
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline {
            if focusedExerciseVisible(named: name, in: app) {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return focusedExerciseVisible(named: name, in: app)
    }

    /// Header / actions can sit above the fold after the logger scrolled to Wt.
    /// The focused nav bar sits at the bottom of the exercise section.
    /// Downward swipes are skipped while the logger is already at the top.
    @MainActor
    private func revealFocusedExerciseChromeIfNeeded(named name: String, in app: XCUIApplication) {
        if focusedExerciseNavVisible(named: name, in: app)
            || selectedExercisePillExists(named: name, in: app) {
            return
        }
        scrollWorkoutLogger(in: app, revealBelow: true)
        if focusedExerciseNavVisible(named: name, in: app)
            || selectedExercisePillExists(named: name, in: app) {
            return
        }
        scrollWorkoutLogger(in: app, revealBelow: false)
    }

    private func exercisePillPredicate(for name: String) -> NSPredicate {
        let abbreviated = abbreviatedExerciseName(name)
        return NSPredicate(
            format: "label CONTAINS[c] %@ AND (label CONTAINS[c] %@ OR label CONTAINS[c] %@)",
            "work sets",
            name,
            abbreviated
        )
    }

    private func abbreviatedExerciseName(_ name: String) -> String {
        if name.count <= 14 { return name }
        return String(name.prefix(12)) + "…"
    }

    /// Confirms the logger itself is on this exercise. Plan rows behind the
    /// sheet can still expose the full name, and iOS 26 can omit an off-screen
    /// header after the focused section scrolls. Off-screen pills can also keep
    /// a stale selected trait, so focus requires on-screen chrome: the selected
    /// pill, the focused nav title, or hittable Swap / Skip actions.
    @MainActor
    private func focusedExerciseVisible(named name: String, in app: XCUIApplication) -> Bool {
        if selectedExercisePillExists(named: name, in: app) {
            return true
        }
        if focusedExerciseNavVisible(named: name, in: app) {
            return true
        }
        let actionLabels = [
            "Swap \(name) for this session",
            "Skip \(name)",
            "More actions for \(name)",
            "Repeat last set of \(name)"
        ]
        for label in actionLabels {
            let query = app.buttons.matching(NSPredicate(format: "label == %@", label))
            let limit = min(query.count, 4)
            for index in 0..<limit {
                if FitLogUITestSupport.isSafelyHittable(query.element(boundBy: index), in: app) {
                    return true
                }
            }
        }
        return false
    }

    /// Bottom logger chrome: `Barbell Bench Press, Exercise 1 of 5`.
    @MainActor
    private func focusedExerciseNavVisible(named name: String, in app: XCUIApplication) -> Bool {
        let predicate = NSPredicate(
            format: "label CONTAINS[c] %@ AND label CONTAINS[c] %@",
            name,
            "Exercise "
        )
        if onScreenMatchExists(in: app.staticTexts.matching(predicate), in: app) {
            return true
        }
        return onScreenMatchExists(in: app.otherElements.matching(predicate), in: app)
    }

    @MainActor
    private func onScreenMatchExists(in query: XCUIElementQuery, in app: XCUIApplication) -> Bool {
        let limit = min(query.count, 6)
        for index in 0..<limit {
            let element = query.element(boundBy: index)
            if element.exists, FitLogUITestSupport.hasOnScreenFrame(element, in: app) {
                return true
            }
        }
        return false
    }

    @MainActor
    private func selectedExercisePillExists(named name: String, in app: XCUIApplication) -> Bool {
        let query = app.buttons.matching(exercisePillPredicate(for: name))
        let limit = min(query.count, 12)
        for index in 0..<limit {
            let pill = query.element(boundBy: index)
            // Require an on-screen frame. After Incline is selected, the Bench
            // pill can remain in the tree with a stale `isSelected` trait.
            if pill.exists,
               FitLogUITestSupport.hasOnScreenFrame(pill, in: app),
               pill.isSelected {
                return true
            }
        }
        return false
    }

    @MainActor
    private func stepThroughExercises(named name: String, button: String, in app: XCUIApplication) -> Bool {
        for _ in 0..<5 {
            if focusedExerciseVisible(named: name, in: app) {
                return true
            }
            let control = app.buttons[button].firstMatch
            guard control.waitForExistence(timeout: 1), control.isEnabled else { return false }
            tapElement(control)
            settle(0.4)
        }
        return focusedExerciseVisible(named: name, in: app)
    }

    /// Skip / early-end now presents a reason sheet. The screenshot path never
    /// skips an exercise, but Cancel keeps the logger intact if the sheet appears.
    @MainActor
    private func dismissSkipReasonSheetIfNeeded(in app: XCUIApplication) {
        let sheet = FitLogUITestSupport.identifiedElement(
            app,
            identifier: "fitlog.workout.skipReason"
        )
        let titled = app.navigationBars["Why skip or end early?"]
        guard sheet.exists || titled.exists else { return }
        let cancel = app.buttons["Cancel"].firstMatch
        if cancel.exists, FitLogUITestSupport.isSafelyHittable(cancel, in: app) {
            cancel.tap()
            settle(0.3)
        }
    }

    @MainActor
    private func dismissEaseBackInOfferIfNeeded(in app: XCUIApplication) {
        let sheet = FitLogUITestSupport.identifiedElement(
            app,
            identifier: "fitlog.easeBackIn.offer"
        )
        guard sheet.exists else { return }
        let notNow = app.buttons["Not now"].firstMatch
        if notNow.exists, FitLogUITestSupport.isSafelyHittable(notNow, in: app) {
            notNow.tap()
            settle(0.3)
        }
    }

    @MainActor
    private func finishWorkoutAndOpenShareCard(in app: XCUIApplication) {
        dismissSkipReasonSheetIfNeeded(in: app)
        tapFinishWorkout(in: app)

        _ = tapFirstHittableIfPresent(
            in: app,
            matching: NSPredicate(format: "label == %@", "Finish anyway"),
            timeout: 3
        )
        if !tapFirstHittableIfPresent(
            in: app,
            matching: NSPredicate(format: "label == %@", "Skip cardio finisher"),
            timeout: 2
        ) {
            if !tapFirstHittableIfPresent(
                in: app,
                matching: NSPredicate(format: "label == %@", "Skip"),
                timeout: 1
            ) {
                _ = tapFirstHittableIfPresent(
                    in: app,
                    matching: NSPredicate(format: "label == %@", "Not now"),
                    timeout: 1
                )
            }
        }

        XCTAssertTrue(
            app.navigationBars["Workout complete"].waitForExistence(timeout: 15),
            "Finishing Push A should show the workout completion summary"
        )
        waitForPROverlayToClear(in: app)

        let openedShare = tapFirstHittableIfPresent(
            in: app,
            matching: NSPredicate(format: "identifier == %@", "fitlog.completion.imageShare"),
            timeout: 6
        ) || tapFirstHittableIfPresent(
            in: app,
            matching: NSPredicate(format: "label == %@", "Image"),
            timeout: 4
        )
        XCTAssertTrue(openedShare, "Completion summary should offer Image share")
        waitForShareCardPreview(in: app)
        expandShareSheetForControls(in: app)
        selectShareCardPRIfAvailable(in: app)
        ensureShareCardVisible(in: app)
        waitForShareCardPreview(in: app)
    }

    /// Waits until the Carbide Image share preview is fully presented, not the
    /// Workout Complete summary sitting behind a still-animating sheet.
    @MainActor
    private func waitForShareCardPreview(in app: XCUIApplication) {
        XCTAssertTrue(
            app.navigationBars["Share workout"].waitForExistence(timeout: 10),
            "PR / workout share card sheet should open"
        )
        let preview = FitLogUITestSupport.identifiedElement(app, identifier: "fitlog.share.preview")
        XCTAssertTrue(
            preview.waitForExistence(timeout: 8),
            "Share workout preview should be on screen"
        )
        let card = FitLogUITestSupport.identifiedElement(app, identifier: "fitlog.share.card")
        XCTAssertTrue(
            card.waitForExistence(timeout: 8),
            "Carbide share card image should render in the preview"
        )
        let deadline = Date().addingTimeInterval(6)
        while Date() < deadline {
            if FitLogUITestSupport.hasOnScreenFrame(card, in: app) {
                break
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        XCTAssertTrue(
            FitLogUITestSupport.hasOnScreenFrame(card, in: app),
            "Carbide share card preview should be fully presented before capture"
        )
        let cardLabel = card.label
        XCTAssertTrue(
            cardLabel.contains("New personal record")
                || cardLabel.contains("Logged with Carbide")
                || cardLabel.contains("225")
                || cardLabel.contains("Push A"),
            "Share preview should show the rendered Carbide card, not the completion summary"
        )
        XCTAssertFalse(
            cardLabel.contains("1100"),
            "Share card should not show the 1100 lb clamp placeholder"
        )
        let close = app.navigationBars["Share workout"].buttons["Close"].firstMatch
        XCTAssertTrue(
            close.waitForExistence(timeout: 4)
                || FitLogUITestSupport.identifiedElement(app, identifier: "fitlog.share.close")
                    .waitForExistence(timeout: 2),
            "Share preview Close should be visible"
        )
        XCTAssertTrue(
            app.navigationBars["Share workout"].exists,
            "Share card capture must keep the Share workout preview in front"
        )
    }

    /// Header Finish is unique after the plan nav bar is suppressed.
    @MainActor
    private func tapFinishWorkout(in app: XCUIApplication) {
        let identified = app.descendants(matching: .any)["fitlog.workout.finish"].firstMatch
        if identified.waitForExistence(timeout: 6) {
            tapElement(identified)
            return
        }
        let labeled = app.buttons["Finish workout"].firstMatch
        if labeled.waitForExistence(timeout: 2) {
            tapElement(labeled)
            return
        }
        XCTAssertTrue(
            tapFirstHittableIfPresent(
                in: app,
                matching: NSPredicate(format: "label == %@", "Finish workout"),
                timeout: 4
            ),
            "Finish workout should be available"
        )
    }

    @MainActor
    private func selectShareCardPRIfAvailable(in app: XCUIApplication) {
        if tapFirstHittableIfPresent(
            in: app,
            matching: NSPredicate(format: "identifier == %@", "fitlog.share.variant.pr"),
            timeout: 3
        ) {
            return
        }
        _ = tapFirstHittableIfPresent(
            in: app,
            matching: NSPredicate(format: "label == %@", "PR"),
            timeout: 2
        )
    }

    /// Medium-detent share sheets can expose `fitlog.share.readiness` in the
    /// accessibility tree while the switch is still clipped. Expanding first
    /// keeps the later tap on the switch instead of the sheet chrome.
    @MainActor
    private func expandShareSheetForControls(in app: XCUIApplication) {
        let nav = app.navigationBars["Share workout"]
        if nav.exists {
            nav.swipeUp()
            settle(0.4)
            return
        }
        let preview = FitLogUITestSupport.identifiedElement(app, identifier: "fitlog.share.preview")
        if preview.exists {
            preview.swipeUp()
            settle(0.4)
        }
    }

    /// Bring the PR card back on screen after scrolling the share sheet to the
    /// readiness switch. Swipe the preview, not the dimmed Workout Complete sheet.
    @MainActor
    private func ensureShareCardVisible(in app: XCUIApplication) {
        let card = FitLogUITestSupport.identifiedElement(app, identifier: "fitlog.share.card")
        if FitLogUITestSupport.hasOnScreenFrame(card, in: app) {
            return
        }
        let preview = FitLogUITestSupport.identifiedElement(app, identifier: "fitlog.share.preview")
        if preview.exists {
            preview.swipeDown()
            settle(0.4)
        }
    }

    @MainActor
    private func shareReadinessSwitch(in app: XCUIApplication) -> XCUIElement {
        let identified = app.switches["fitlog.share.readiness"].firstMatch
        if identified.exists {
            return identified
        }
        return app.switches.matching(
            NSPredicate(format: "label CONTAINS 'Show Readiness'")
        ).firstMatch
    }

    @MainActor
    private func revealShareReadinessSwitch(in app: XCUIApplication) -> XCUIElement {
        var toggle = shareReadinessSwitch(in: app)
        for _ in 0..<3 {
            if toggle.exists, FitLogUITestSupport.isSafelyHittable(toggle, in: app) {
                return toggle
            }
            let preview = FitLogUITestSupport.identifiedElement(app, identifier: "fitlog.share.preview")
            if preview.exists {
                preview.swipeUp()
                settle(0.3)
            } else {
                expandShareSheetForControls(in: app)
            }
            toggle = shareReadinessSwitch(in: app)
        }
        return toggle
    }

    @MainActor
    private func enableShareCardReadinessIfAvailable(in app: XCUIApplication) {
        expandShareSheetForControls(in: app)
        let toggle = revealShareReadinessSwitch(in: app)
        if toggle.waitForExistence(timeout: 4), toggle.isEnabled {
            let value = toggle.value as? String
            if value == "0" || value == "Off",
               FitLogUITestSupport.isSafelyHittable(toggle, in: app) {
                // Never coordinate-tap this switch. A miss on a clipped medium
                // sheet dismisses Share workout and leaves Workout Complete.
                toggle.tap()
                settle(0.4)
            }
        }
        reopenShareCardIfNeeded(in: app)
        expandShareSheetForControls(in: app)
        ensureShareCardVisible(in: app)
    }

    /// If a share-sheet tap dismissed the preview, Image on Workout Complete
    /// brings the PR card back before the 05 capture.
    @MainActor
    private func reopenShareCardIfNeeded(in app: XCUIApplication) {
        dismissSystemShareSheetIfPresent(in: app)
        if app.navigationBars["Share workout"].exists {
            return
        }
        guard app.navigationBars["Workout complete"].waitForExistence(timeout: 4) else {
            return
        }
        let opened = tapFirstHittableIfPresent(
            in: app,
            matching: NSPredicate(format: "identifier == %@", "fitlog.completion.imageShare"),
            timeout: 6
        ) || tapFirstHittableIfPresent(
            in: app,
            matching: NSPredicate(format: "label == %@", "Image"),
            timeout: 4
        )
        guard opened else { return }
        waitForShareCardPreview(in: app)
        expandShareSheetForControls(in: app)
        selectShareCardPRIfAvailable(in: app)
        waitForShareCardPreview(in: app)
    }

    @MainActor
    private func dismissSystemShareSheetIfPresent(in app: XCUIApplication) {
        let activity = app.otherElements["ActivityListView"].firstMatch
        guard activity.exists else { return }
        let close = app.buttons["Close"].firstMatch
        if close.waitForExistence(timeout: 2) {
            tapElement(close)
        }
    }

    @MainActor
    private func dismissShareAndCompletion(in app: XCUIApplication) {
        dismissSystemShareSheetIfPresent(in: app)
        if app.navigationBars["Share workout"].exists {
            let close = FitLogUITestSupport.identifiedElement(app, identifier: "fitlog.share.close")
            if close.waitForExistence(timeout: 4) {
                tapElement(close)
            } else {
                let navClose = app.navigationBars["Share workout"].buttons["Close"].firstMatch
                if navClose.waitForExistence(timeout: 2) {
                    tapElement(navClose)
                }
            }
        }
        let done = app.navigationBars["Workout complete"].buttons["Done"].firstMatch
        if done.waitForExistence(timeout: 6) {
            tapElement(done)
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
        XCTAssertTrue(
            tapSubscriptionRow(in: app, timeout: 8),
            "More should list Subscription"
        )
        XCTAssertTrue(
            app.navigationBars["Subscription"].waitForExistence(timeout: 10),
            "Subscription settings should open"
        )

        if tapSubscriptionUpgradeIfPresent(in: app, timeout: 4) {
            waitForPaywall(in: app)
            return app
        }

        // premiumLifter already has Premium, so More → Subscription shows Active.
        // App Store frame 6 needs the shipping paywall with monthly/annual prices.
        app.terminate()
        let freeApp = launchCarbideApp(persona: "returningFree")
        FitLogUITestSupport.tapTab("More", in: freeApp)
        XCTAssertTrue(
            tapSubscriptionRow(in: freeApp, timeout: 8),
            "More should list Subscription"
        )
        XCTAssertTrue(
            freeApp.navigationBars["Subscription"].waitForExistence(timeout: 10),
            "Subscription settings should open"
        )
        XCTAssertTrue(
            tapSubscriptionUpgradeIfPresent(in: freeApp, timeout: 10),
            "Free persona should offer Upgrade to Premium"
        )
        waitForPaywall(in: freeApp)
        return freeApp
    }

    @MainActor
    private func tapSubscriptionRow(in app: XCUIApplication, timeout: TimeInterval) -> Bool {
        _ = app.navigationBars["More"].waitForExistence(timeout: timeout)

        let predicate = NSPredicate(
            format: "label == %@ OR label BEGINSWITH %@",
            "Subscription",
            "Subscription,"
        )
        if tapHittableMoreRow(in: app, matching: predicate) {
            return true
        }

        // Account & Premium sits below Training after More was grouped,
        // so Subscription is often off-screen on first paint.
        let subscriptionMatch = app.descendants(matching: .any).matching(predicate).firstMatch
        let maxSwipes = 8
        for _ in 0..<maxSwipes {
            let moreList = moreTabScrollContainer(in: app)
            _ = moreList.waitForExistence(timeout: 2)
            moreList.swipeUp()
            settle(0.3)
            _ = subscriptionMatch.waitForExistence(timeout: 1)
            if tapHittableMoreRow(in: app, matching: predicate) {
                return true
            }
        }
        return false
    }

    /// Taps a More-list row only when it exists and is hittable on screen.
    @MainActor
    private func tapHittableMoreRow(in app: XCUIApplication, matching predicate: NSPredicate) -> Bool {
        let queries: [XCUIElementQuery] = [
            app.buttons.matching(predicate),
            app.cells.matching(predicate),
            app.staticTexts.matching(predicate),
            app.otherElements.matching(predicate)
        ]
        for query in queries {
            let limit = min(query.count, 8)
            for index in 0..<limit {
                let element = query.element(boundBy: index)
                guard element.exists else { continue }
                if FitLogUITestSupport.isSafelyHittable(element, in: app) {
                    element.tap()
                    return true
                }
            }
        }
        return false
    }

    /// Visible More list / scroll container. Home and History lists can stay in
    /// the hierarchy after those tabs, so `firstMatch` is not enough.
    @MainActor
    private func moreTabScrollContainer(in app: XCUIApplication) -> XCUIElement {
        let moreRow = NSPredicate(
            format: "label == %@ OR label BEGINSWITH %@ OR label == %@ OR label BEGINSWITH %@",
            "Injuries & limitations",
            "Injuries & limitations,",
            "Load increments",
            "Load increments,"
        )
        if let match = firstOnScreenScrollContainer(in: app.collectionViews.containing(moreRow), app: app) {
            return match
        }
        if let match = firstOnScreenScrollContainer(in: app.tables.containing(moreRow), app: app) {
            return match
        }
        if let match = firstOnScreenScrollContainer(in: app.scrollViews.containing(moreRow), app: app) {
            return match
        }
        if let match = firstOnScreenScrollContainer(in: app.collectionViews, app: app) {
            return match
        }
        if let match = firstOnScreenScrollContainer(in: app.tables, app: app) {
            return match
        }
        if let match = firstOnScreenScrollContainer(in: app.scrollViews, app: app) {
            return match
        }
        return app
    }

    @MainActor
    private func firstOnScreenScrollContainer(
        in query: XCUIElementQuery,
        app: XCUIApplication
    ) -> XCUIElement? {
        let limit = min(query.count, 8)
        for index in 0..<limit {
            let element = query.element(boundBy: index)
            if FitLogUITestSupport.hasOnScreenFrame(element, in: app) {
                return element
            }
        }
        return nil
    }

    /// Home and Plan keep an "Upgrade to Premium" header control in the tab hierarchy.
    /// Prefer the Subscription settings row while that screen is visible.
    @MainActor
    private func tapSubscriptionUpgradeIfPresent(in app: XCUIApplication, timeout: TimeInterval) -> Bool {
        tapFirstHittableIfPresent(
            in: app,
            matching: NSPredicate(
                format: "label == %@ AND identifier != %@ AND identifier != %@",
                "Upgrade to Premium",
                "fitlog.home.premiumUpgrade",
                "fitlog.plan.premiumUpgrade"
            ),
            timeout: timeout
        )
    }

    @MainActor
    private func waitForPaywall(in app: XCUIApplication) {
        let price = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS '$5.99' OR label CONTAINS '$49.99' OR label CONTAINS 'Premium'")
        ).firstMatch
        XCTAssertTrue(
            price.waitForExistence(timeout: 15)
                || app.buttons["Restore purchases"].firstMatch.waitForExistence(timeout: 4)
                || app.staticTexts["Premium"].firstMatch.waitForExistence(timeout: 4),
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
        // Keyboard Done lives on the accessory toolbar. An app-wide Done query can
        // hit the workout logger's exercise Done and leave the logger.
        let toolbarDone = app.toolbars.buttons["Done"].firstMatch
        if toolbarDone.exists {
            tapElement(toolbarDone)
        } else if app.keyboards.buttons["Done"].firstMatch.exists {
            tapElement(app.keyboards.buttons["Done"].firstMatch)
        } else if app.navigationBars.firstMatch.exists {
            app.navigationBars.firstMatch.tap()
        }
        settle(0.3)
    }

    @MainActor
    private func dismissCoachKeyboard(in app: XCUIApplication) {
        guard app.keyboards.firstMatch.exists else { return }
        let toolbarDone = app.toolbars.buttons["Done"].firstMatch
        if toolbarDone.exists {
            tapElement(toolbarDone)
        } else if app.keyboards.buttons["Done"].firstMatch.exists {
            tapElement(app.keyboards.buttons["Done"].firstMatch)
        } else {
            app.navigationBars["Coach"].tap()
        }
    }

    @MainActor
    private func dismissPRBannerIfNeeded(in app: XCUIApplication) {
        FitLogUITestSupport.dismissPersonalRecordBannerIfNeeded(in: app, appearanceTimeout: 1)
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

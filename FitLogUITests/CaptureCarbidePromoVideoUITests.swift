//
//  CaptureCarbidePromoVideoUITests.swift
//  FitLogUITests
//
//  On-demand Carbide v1.3 Simulator promo-video walkthrough.
//  Skipped unless CARBIDE_CAPTURE_VIDEO=1 is in the test runner environment.
//  xcodebuild forwards TEST_RUNNER_CARBIDE_CAPTURE_VIDEO=1 with the prefix stripped.
//

import XCTest

final class CaptureCarbidePromoVideoUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(
            Self.isVideoCaptureEnabled,
            "On-demand Carbide promo video capture only"
        )
        XCUIDevice.shared.appearance = .dark
    }

    /// `xcodebuild test` injects `TEST_RUNNER_*` into the UI-test runner with the prefix removed.
    private static var isVideoCaptureEnabled: Bool {
        let env = ProcessInfo.processInfo.environment
        return env["CARBIDE_CAPTURE_VIDEO"] == "1"
            || env["TEST_RUNNER_CARBIDE_CAPTURE_VIDEO"] == "1"
    }

    @MainActor
    func testCaptureCarbideV13PromoVideo() throws {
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

        let app = launchCarbideApp(persona: "premiumLifter")
        dismissTransientChrome(in: app)

        // Beat 1 — active Push A with the Prev column, then a checked-off set and rest timer.
        startPushAWorkout(in: app)
        XCTAssertTrue(
            app.buttons["Finish workout"].firstMatch.waitForExistence(timeout: 12)
                || app.descendants(matching: .any)["fitlog.workout.header"].firstMatch.waitForExistence(timeout: 2),
            "Beat 1 should open the active Push A logger"
        )
        XCTAssertTrue(
            focusedExerciseVisible(named: "Barbell Bench Press", in: app)
                || app.staticTexts["Barbell Bench Press"].waitForExistence(timeout: 6),
            "Beat 1 should focus Barbell Bench Press on Push A"
        )
        revealSetTable(in: app)
        XCTAssertTrue(
            prevColumnOnScreen(in: app),
            "Beat 1 should show the Prev column beside today's sets"
        )
        hold(1.8)

        checkOffCurrentSet(in: app)
        XCTAssertTrue(
            loggedSetCountVisible(in: app, count: 1),
            "Beat 1 should log the Barbell Bench Press set before the rest timer starts"
        )
        XCTAssertTrue(
            waitForRestTimer(in: app, timeout: 8),
            "Beat 1 should show the live in-app rest timer after checking off a set"
        )
        hold(3.0)
        skipRestTimerIfNeeded(in: app)
        waitForPROverlayToClear(in: app)

        // Beat 2 — Home recovery guardrail, then swap today's plan to Legs A.
        // Carbide screenshot seed logs Push A yesterday, so Home shows Recovery conflict
        // (Chest % recovered) rather than High fatigue. The card stays visible while
        // Push A is minimized / in progress.
        minimizeActiveWorkout(in: app)
        FitLogUITestSupport.tapTab("Home", in: app)
        revealRecoveryGuardrail(in: app)
        XCTAssertTrue(
            recoveryGuardrailVisible(in: app),
            "Beat 2 should show the Home recovery guardrail while Push A is in progress"
        )
        XCTAssertTrue(
            chestRecoveredCopyVisible(in: app),
            "Beat 2 should show Chest recovery percent on the guardrail card"
        )
        let swap = swapToLegsAControl(in: app)
        XCTAssertTrue(
            swap.waitForExistence(timeout: 6)
                && FitLogUITestSupport.hasOnScreenFrame(swap, in: app),
            "Beat 2 should offer Swap to Legs A"
        )
        hold(2.0)
        tapElement(swap)
        XCTAssertTrue(
            swappedToLegsAVisible(in: app),
            "Beat 2 should swap today's workout to Legs A"
        )
        hold(3.0)

        // Beat 3 — resume the in-progress Push A, log a PR, and hold on the share card.
        resumeActivePushA(in: app)
        skipRestTimerIfNeeded(in: app)
        revealSetTable(in: app)
        logPRBenchSet(in: app)
        waitForPROverlayToClear(in: app)
        skipRestTimerIfNeeded(in: app)
        finishWorkoutAndOpenShareCard(in: app)
        expandShareSheetForControls(in: app)
        selectShareCardPRIfAvailable(in: app)
        ensureShareCardVisible(in: app)
        waitForShareCardPreview(in: app)
        hold(3.0)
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
            "Main tab bar should appear after Carbide promo launch"
        )
        FitLogUITestSupport.tapTab("Home", in: app)
        return app
    }

    // MARK: - Beat 1

    /// The inline Prev / Wt / Reps / checkmark row sits below Last time, chips, and
    /// Next set. Off-screen fields can exist in the tree, so Beat 1 must scroll until
    /// the checkmark is actually hittable before tapping it.
    @MainActor
    private func revealSetTable(in app: XCUIApplication) {
        if setTableReady(in: app) {
            return
        }
        for _ in 0..<6 {
            scrollWorkoutLogger(in: app, revealBelow: true)
            if setTableReady(in: app) {
                return
            }
        }
        for _ in 0..<3 {
            scrollWorkoutLogger(in: app, revealBelow: false)
            if setTableReady(in: app) {
                return
            }
        }
        XCTAssertTrue(
            setTableReady(in: app),
            "Workout logger should show the Prev column and Log set checkmark"
        )
    }

    @MainActor
    private func setTableReady(in app: XCUIApplication) -> Bool {
        prevColumnOnScreen(in: app)
            && FitLogUITestSupport.isSafelyHittable(hittableLogSetButton(in: app), in: app)
    }

    @MainActor
    private func prevColumnOnScreen(in app: XCUIApplication) -> Bool {
        // Visible header text is "Prev", but VoiceOver exposes "Previous".
        for label in ["Previous", "Prev"] {
            let header = app.staticTexts[label].firstMatch
            if header.exists, FitLogUITestSupport.hasOnScreenFrame(header, in: app) {
                return true
            }
        }
        let identified = FitLogUITestSupport.identifiedElement(app, identifier: "fitlog.workout.prev.set.1")
        if identified.exists, FitLogUITestSupport.hasOnScreenFrame(identified, in: app) {
            return true
        }
        let previous = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@ OR label BEGINSWITH %@", "Previous", "Previous set")
        ).firstMatch
        return previous.exists && FitLogUITestSupport.hasOnScreenFrame(previous, in: app)
    }

    @MainActor
    private func checkOffCurrentSet(in app: XCUIApplication) {
        revealSetTable(in: app)
        fillDraftIfNeeded(in: app, weight: "185", reps: "8")
        dismissKeyboard(in: app)
        revealSetTable(in: app)
        var logSet = hittableLogSetButton(in: app)
        XCTAssertTrue(
            logSet.waitForExistence(timeout: 8)
                && FitLogUITestSupport.isSafelyHittable(logSet, in: app),
            "Log set checkmark should be on screen"
        )
        if !logSet.isEnabled {
            fillDraftIfNeeded(in: app, weight: "185", reps: "8")
            dismissKeyboard(in: app)
            revealSetTable(in: app)
            logSet = hittableLogSetButton(in: app)
        }
        XCTAssertTrue(logSet.isEnabled, "Log set should enable after weight and reps are entered")
        tapElement(logSet)
        settle(0.4)
        XCTAssertTrue(
            loggedSetCountVisible(in: app, count: 1),
            "Checking off the set should log 1 working set"
        )
    }

    @MainActor
    private func loggedSetCountVisible(in app: XCUIApplication, count: Int) -> Bool {
        let token = count == 1 ? "1 set" : "\(count) sets"
        let deadline = Date().addingTimeInterval(6)
        while Date() < deadline {
            if app.staticTexts[token].exists {
                return true
            }
            let header = app.buttons.matching(
                NSPredicate(
                    format: "label == %@ OR label == %@",
                    "Expand session details",
                    "Collapse session details"
                )
            ).firstMatch
            if header.exists {
                let value = (header.value as? String) ?? ""
                if value.contains(token) {
                    return true
                }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return app.staticTexts[token].exists
    }

    /// Poll without `waitForExistence`. The 1 Hz rest countdown can keep XCTest from
    /// treating the app as idle, which previously timed out even when the bar was up.
    @MainActor
    private func waitForRestTimer(in app: XCUIApplication, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if restTimerOnScreen(in: app) {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return restTimerOnScreen(in: app)
    }

    @MainActor
    private func restTimerOnScreen(in app: XCUIApplication) -> Bool {
        let skip = skipRestButton(in: app)
        if skip.exists, FitLogUITestSupport.hasOnScreenFrame(skip, in: app) {
            return true
        }
        let rest = app.staticTexts["Rest"].firstMatch
        if rest.exists, FitLogUITestSupport.hasOnScreenFrame(rest, in: app) {
            return true
        }
        let timer = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@ OR value CONTAINS %@", "Rest timer", "seconds remaining")
        ).firstMatch
        return timer.exists && FitLogUITestSupport.hasOnScreenFrame(timer, in: app)
    }

    // MARK: - Beat 2

    @MainActor
    private func minimizeActiveWorkout(in app: XCUIApplication) {
        skipRestTimerIfNeeded(in: app)
        if app.tabBars.firstMatch.exists, !app.buttons["Finish workout"].firstMatch.exists {
            return
        }
        let header = app.descendants(matching: .any)["fitlog.workout.header"].firstMatch
        if header.exists {
            let start = header.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            let end = start.withOffset(CGVector(dx: 0, dy: 420))
            start.press(forDuration: 0.05, thenDragTo: end)
            settle(0.8)
        }
        if app.buttons["Finish workout"].firstMatch.exists {
            app.swipeDown()
            settle(0.6)
        }
        if app.buttons["Finish workout"].firstMatch.exists {
            app.swipeDown()
            settle(0.6)
        }
        XCTAssertTrue(
            app.tabBars.firstMatch.waitForExistence(timeout: 8)
                || app.descendants(matching: .any).matching(
                    NSPredicate(format: "label CONTAINS[c] %@", "Workout in progress")
                ).firstMatch.waitForExistence(timeout: 4),
            "Minimizing the logger should return to Home chrome"
        )
    }

    @MainActor
    private func revealRecoveryGuardrail(in app: XCUIApplication) {
        FitLogUITestSupport.tapTab("Home", in: app)
        for _ in 0..<4 {
            app.swipeDown()
            settle(0.2)
        }
        if waitForRecoveryGuardrail(in: app, timeout: 4) {
            return
        }
        for _ in 0..<5 {
            if recoveryGuardrailVisible(in: app) || swapToLegsAControl(in: app).exists {
                return
            }
            app.swipeUp()
            settle(0.25)
        }
    }

    @MainActor
    private func waitForRecoveryGuardrail(in app: XCUIApplication, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if recoveryGuardrailVisible(in: app) {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return recoveryGuardrailVisible(in: app)
    }

    @MainActor
    private func recoveryGuardrailVisible(in app: XCUIApplication) -> Bool {
        let labels = ["Recovery conflict", "High fatigue", "Recovery caution"]
        for label in labels {
            let text = app.staticTexts[label].firstMatch
            if text.exists, FitLogUITestSupport.hasOnScreenFrame(text, in: app) {
                return true
            }
            let combined = element(in: app, labelContains: label)
            if combined.exists, FitLogUITestSupport.hasOnScreenFrame(combined, in: app) {
                return true
            }
        }
        return false
    }

    @MainActor
    private func swappedToLegsAVisible(in app: XCUIApplication) -> Bool {
        if app.staticTexts["Legs A is on the schedule today."].waitForExistence(timeout: 8) {
            return true
        }
        scrollHomeToTop(in: app)
        if app.staticTexts["Legs A"].waitForExistence(timeout: 4),
           !swapToLegsAControl(in: app).exists {
            return true
        }
        return FitLogUITestSupport.libraryWorkout("Legs A", in: app).waitForExistence(timeout: 4)
            && app.staticTexts["Legs A"].exists
    }

    @MainActor
    private func scrollHomeToTop(in app: XCUIApplication) {
        FitLogUITestSupport.tapTab("Home", in: app)
        for _ in 0..<4 {
            if FitLogUITestSupport.todayHero(in: app).exists {
                return
            }
            app.swipeDown()
            settle(0.2)
        }
    }

    @MainActor
    private func chestRecoveredCopyVisible(in app: XCUIApplication) -> Bool {
        let predicate = NSPredicate(
            format: "label CONTAINS %@ AND label CONTAINS %@",
            "Chest",
            "% recovered"
        )
        if app.staticTexts.matching(predicate).firstMatch.waitForExistence(timeout: 6) {
            return true
        }
        return app.descendants(matching: .any).matching(predicate).firstMatch.waitForExistence(timeout: 3)
    }

    @MainActor
    private func swapToLegsAControl(in app: XCUIApplication) -> XCUIElement {
        let button = app.buttons["Swap to Legs A"].firstMatch
        if button.exists {
            return button
        }
        return app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@", "Swap to Legs A")
        ).firstMatch
    }

    // MARK: - Beat 3

    @MainActor
    private func resumeActivePushA(in app: XCUIApplication) {
        if waitForActiveWorkoutLogger(in: app, timeout: 1) {
            return
        }
        FitLogUITestSupport.tapTab("Home", in: app)
        scrollHomeToTop(in: app)
        revealHomeResumeControls(in: app)
        _ = tapIfOnScreen(app.buttons["Log Sets"].firstMatch, in: app)
        if !waitForActiveWorkoutLogger(in: app, timeout: 2) {
            _ = tapIfOnScreen(app.buttons["Open workout"].firstMatch, in: app)
        }
        let resume = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS[c] %@", "Workout in progress")
        ).firstMatch
        if !waitForActiveWorkoutLogger(in: app, timeout: 2) {
            _ = tapIfOnScreen(resume, in: app)
        }
        if !waitForActiveWorkoutLogger(in: app, timeout: 2) {
            revealHomeResumeControls(in: app)
            _ = tapIfOnScreen(app.buttons["Log Sets"].firstMatch, in: app)
        }
        XCTAssertTrue(
            waitForActiveWorkoutLogger(in: app, timeout: 12),
            "Beat 3 should resume the in-progress Push A logger"
        )
        focusExercise(named: "Barbell Bench Press", in: app)
    }

    /// Beat 2 can leave Home scrolled to the recovery card. Bring Log Sets /
    /// Open workout back on screen before tapping them.
    @MainActor
    private func revealHomeResumeControls(in app: XCUIApplication) {
        for _ in 0..<4 {
            let logSets = app.buttons["Log Sets"].firstMatch
            if logSets.exists, FitLogUITestSupport.hasOnScreenFrame(logSets, in: app) {
                return
            }
            let openWorkout = app.buttons["Open workout"].firstMatch
            if openWorkout.exists, FitLogUITestSupport.hasOnScreenFrame(openWorkout, in: app) {
                return
            }
            app.swipeDown()
            settle(0.2)
        }
    }

    @MainActor
    private func logPRBenchSet(in app: XCUIApplication) {
        revealSetTable(in: app)
        fillDraftIfNeeded(in: app, weight: "225", reps: "5")
        dismissKeyboard(in: app)
        revealSetTable(in: app)
        var logSet = hittableLogSetButton(in: app)
        XCTAssertTrue(
            logSet.waitForExistence(timeout: 8)
                && FitLogUITestSupport.isSafelyHittable(logSet, in: app),
            "Log set should be on screen for the PR bench set"
        )
        if !logSet.isEnabled {
            fillDraftIfNeeded(in: app, weight: "225", reps: "5")
            dismissKeyboard(in: app)
            revealSetTable(in: app)
            logSet = hittableLogSetButton(in: app)
        }
        XCTAssertTrue(logSet.isEnabled, "Log set should enable for 225 lb × 5")
        tapElement(logSet)
        settle(0.6)
    }

    // MARK: - Shared workout helpers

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
        if logSets.waitForExistence(timeout: 2), tapIfOnScreen(logSets, in: app) {
            return finishWorkoutExists(in: app, timeout: 8)
                || app.buttons["Finish workout"].firstMatch.waitForExistence(timeout: 4)
        }
        let resume = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS[c] %@", "Workout in progress")
        ).firstMatch
        if resume.waitForExistence(timeout: 1), tapIfOnScreen(resume, in: app) {
            _ = tapIfOnScreen(app.buttons["Log Sets"].firstMatch, in: app)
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
    private func fillDraftIfNeeded(in app: XCUIApplication, weight: String, reps: String) {
        skipRestTimerIfNeeded(in: app)
        var weightField = hittableDraftField(in: app, placeholder: "Wt")
        if !weightField.waitForExistence(timeout: 4)
            || !FitLogUITestSupport.isSafelyHittable(weightField, in: app) {
            revealSetTable(in: app)
            weightField = hittableDraftField(in: app, placeholder: "Wt")
        }
        XCTAssertTrue(weightField.waitForExistence(timeout: 4), "Weight field should exist")
        XCTAssertTrue(
            FitLogUITestSupport.isSafelyHittable(weightField, in: app),
            "Weight field should be on screen before logging"
        )
        replaceText(in: weightField, with: weight)
        let repsField = hittableDraftField(in: app, placeholder: "Reps")
        XCTAssertTrue(repsField.waitForExistence(timeout: 3), "Reps field should exist")
        replaceText(in: repsField, with: reps)
        dismissKeyboard(in: app)
    }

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

    private func fieldShows(_ field: XCUIElement, value: String) -> Bool {
        normalizedFieldValue(field) == value
    }

    private func normalizedFieldValue(_ field: XCUIElement) -> String {
        let current = ((field.value as? String) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let placeholder = (field.placeholderValue ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if current.isEmpty || current == placeholder {
            return ""
        }
        if let number = Double(current), number == floor(number) {
            return String(Int(number))
        }
        return current
    }

    @MainActor
    private func scrollWorkoutLogger(in app: XCUIApplication, revealBelow: Bool) {
        skipRestTimerIfNeeded(in: app)
        // A swipe-down at the top of the calm logger drags the workout sheet.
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

    /// Prefer the vertical logger list over the horizontal exercise-pill strip.
    @MainActor
    private func workoutLoggerList(in app: XCUIApplication) -> XCUIElement {
        let marker = NSPredicate(
            format: "placeholderValue == %@ OR label == %@ OR label == %@ OR label CONTAINS %@",
            "Wt",
            "Previous",
            "Prev",
            "Last time"
        )
        for query in [app.collectionViews, app.tables, app.scrollViews] {
            let limit = min(query.count, 6)
            for index in 0..<limit {
                let element = query.element(boundBy: index)
                if element.exists,
                   FitLogUITestSupport.hasOnScreenFrame(element, in: app),
                   element.descendants(matching: .any).matching(marker).firstMatch.exists {
                    return element
                }
            }
        }
        if app.tables.firstMatch.exists {
            return app.tables.firstMatch
        }
        return app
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
    private func skipRestTimerIfNeeded(in app: XCUIApplication) {
        var skip = skipRestButton(in: app)
        if !skip.exists {
            settle(0.4)
            skip = skipRestButton(in: app)
        }
        guard skip.exists else { return }
        if !tapIfOnScreen(skip, in: app) {
            return
        }
        _ = skip.waitForNonExistence(timeout: 3)
        settle(0.3)
    }

    @MainActor
    private func focusExercise(named name: String, in app: XCUIApplication) {
        if focusedExerciseVisible(named: name, in: app) {
            return
        }
        let abbreviated = name.count <= 14 ? name : String(name.prefix(12)) + "…"
        let predicate = NSPredicate(
            format: "label CONTAINS[c] %@ AND (label CONTAINS[c] %@ OR label CONTAINS[c] %@)",
            "work sets",
            name,
            abbreviated
        )
        skipRestTimerIfNeeded(in: app)
        if tapFirstHittableIfPresent(in: app, matching: predicate, timeout: 3),
           focusedExerciseVisible(named: name, in: app) {
            return
        }
        revealExercisePill(matching: predicate, in: app)
        if tapFirstHittableIfPresent(in: app, matching: predicate, timeout: 3),
           focusedExerciseVisible(named: name, in: app) {
            return
        }
        for _ in 0..<4 {
            let previous = app.buttons["Previous exercise"].firstMatch
            guard previous.waitForExistence(timeout: 1), previous.isEnabled else { break }
            tapElement(previous)
            settle(0.3)
            if focusedExerciseVisible(named: name, in: app) {
                return
            }
        }
        XCTAssertTrue(
            focusedExerciseVisible(named: name, in: app),
            "Should focus exercise \(name)"
        )
    }

    /// The pill strip centers the current exercise, so an earlier lift can sit
    /// off-screen. Scroll the horizontal strip instead of the workout list.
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
            if FitLogUITestSupport.isSafelyHittable(query.element(boundBy: index), in: app) {
                return true
            }
        }
        return false
    }

    @MainActor
    private func swipeExercisePillStrip(in app: XCUIApplication, revealEarlier: Bool) {
        let strip = exercisePillStrip(in: app)
        guard strip.exists, FitLogUITestSupport.hasOnScreenFrame(strip, in: app) else { return }
        if revealEarlier {
            strip.swipeRight()
        } else {
            strip.swipeLeft()
        }
        settle(0.3)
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
    private func focusedExerciseVisible(named name: String, in app: XCUIApplication) -> Bool {
        let abbreviated = name.count <= 14 ? name : String(name.prefix(12)) + "…"
        let pill = app.buttons.matching(
            NSPredicate(
                format: "label CONTAINS[c] %@ AND (label CONTAINS[c] %@ OR label CONTAINS[c] %@)",
                "work sets",
                name,
                abbreviated
            )
        )
        let limit = min(pill.count, 8)
        for index in 0..<limit {
            let element = pill.element(boundBy: index)
            if element.exists,
               FitLogUITestSupport.hasOnScreenFrame(element, in: app),
               element.isSelected {
                return true
            }
        }
        return app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] %@ AND label CONTAINS[c] %@", name, "Exercise ")
        ).firstMatch.exists
    }

    @MainActor
    private func finishWorkoutAndOpenShareCard(in app: XCUIApplication) {
        skipRestTimerIfNeeded(in: app)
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
    }

    @MainActor
    private func waitForShareCardPreview(in app: XCUIApplication) {
        XCTAssertTrue(
            app.navigationBars["Share workout"].waitForExistence(timeout: 10),
            "PR share card sheet should open"
        )
        let preview = FitLogUITestSupport.identifiedElement(app, identifier: "fitlog.share.preview")
        XCTAssertTrue(preview.waitForExistence(timeout: 8), "Share workout preview should be on screen")
        let card = FitLogUITestSupport.identifiedElement(app, identifier: "fitlog.share.card")
        XCTAssertTrue(card.waitForExistence(timeout: 8), "Carbide share card image should render")
        let deadline = Date().addingTimeInterval(6)
        while Date() < deadline {
            if FitLogUITestSupport.hasOnScreenFrame(card, in: app) {
                break
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        XCTAssertTrue(
            FitLogUITestSupport.hasOnScreenFrame(card, in: app),
            "Carbide share card preview should be fully presented"
        )
        let cardLabel = card.label
        XCTAssertTrue(
            cardLabel.contains("New personal record")
                || cardLabel.contains("Logged with Carbide")
                || cardLabel.contains("225")
                || cardLabel.contains("Push A"),
            "Share preview should show the rendered Carbide card"
        )
        XCTAssertTrue(
            app.navigationBars["Share workout"].buttons["Close"].firstMatch.waitForExistence(timeout: 4)
                || FitLogUITestSupport.identifiedElement(app, identifier: "fitlog.share.close")
                    .waitForExistence(timeout: 2),
            "Share preview Close should be visible"
        )
    }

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

    // MARK: - Chrome

    @MainActor
    private func tapElement(_ element: XCUIElement) {
        let app = XCUIApplication()
        if tapIfOnScreen(element, in: app) {
            return
        }
        XCTFail("Refusing to tap an off-screen control")
    }

    /// Optional resume / chrome taps must not abort the test when the control
    /// exists off-screen. Callers can fall through to another on-screen path.
    @MainActor
    @discardableResult
    private func tapIfOnScreen(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        guard element.exists else { return false }
        if FitLogUITestSupport.isSafelyHittable(element, in: app) {
            element.tap()
            return true
        }
        if FitLogUITestSupport.hasOnScreenFrame(element, in: app) {
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            return true
        }
        return false
    }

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
    private func element(in app: XCUIApplication, labelContains text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", text)
        ).firstMatch
    }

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
    private func waitForPROverlayToClear(in app: XCUIApplication) {
        FitLogUITestSupport.dismissPersonalRecordBannerIfNeeded(in: app, appearanceTimeout: 1)
        let trophy = app.images["trophy.fill"]
        if trophy.waitForExistence(timeout: 1.5) {
            settle(4.0)
        } else {
            settle(0.4)
        }
        FitLogUITestSupport.dismissPersonalRecordBannerIfNeeded(in: app, appearanceTimeout: 0.5)
    }

    private func hold(_ seconds: TimeInterval) {
        Thread.sleep(forTimeInterval: seconds)
    }

    private func settle(_ seconds: TimeInterval = 1.0) {
        Thread.sleep(forTimeInterval: seconds)
    }
}

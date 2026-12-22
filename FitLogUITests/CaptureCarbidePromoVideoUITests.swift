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
            app.navigationBars["Current Workout"].waitForExistence(timeout: 12)
                || app.buttons["Finish workout"].firstMatch.waitForExistence(timeout: 4),
            "Beat 1 should open the active Push A logger"
        )
        XCTAssertTrue(
            focusedExerciseVisible(named: "Barbell Bench Press", in: app)
                || app.staticTexts["Barbell Bench Press"].waitForExistence(timeout: 6),
            "Beat 1 should focus Barbell Bench Press on Push A"
        )
        revealPrevColumn(in: app)
        XCTAssertTrue(
            prevColumnVisible(in: app),
            "Beat 1 should show the Prev column beside today's sets"
        )
        hold(1.8)

        checkOffCurrentSet(in: app)
        XCTAssertTrue(
            restTimerVisible(in: app),
            "Beat 1 should show the live in-app rest timer after checking off a set"
        )
        hold(3.0)
        skipRestTimerIfNeeded(in: app)
        waitForPROverlayToClear(in: app)

        // Beat 2 — Home recovery guardrail, then swap today's plan to Legs A.
        minimizeActiveWorkout(in: app)
        FitLogUITestSupport.tapTab("Home", in: app)
        revealRecoveryGuardrail(in: app)
        XCTAssertTrue(
            app.staticTexts["High fatigue"].waitForExistence(timeout: 8)
                || element(in: app, labelContains: "High fatigue").waitForExistence(timeout: 2),
            "Beat 2 should show the High fatigue recovery guardrail"
        )
        XCTAssertTrue(
            chestRecoveredCopyVisible(in: app),
            "Beat 2 should show Chest recovery percent on the guardrail card"
        )
        let swap = swapToLegsAControl(in: app)
        XCTAssertTrue(
            swap.waitForExistence(timeout: 6),
            "Beat 2 should offer Swap to Legs A"
        )
        hold(2.0)
        tapElement(swap)
        XCTAssertTrue(
            app.staticTexts["Legs A"].waitForExistence(timeout: 8)
                || FitLogUITestSupport.libraryWorkout("Legs A", in: app).waitForExistence(timeout: 4),
            "Beat 2 should swap today's workout to Legs A"
        )
        hold(3.0)

        // Beat 3 — resume the in-progress Push A, log a PR, and hold on the share card.
        resumeActivePushA(in: app)
        skipRestTimerIfNeeded(in: app)
        logPRBenchSet(in: app)
        waitForPROverlayToClear(in: app)
        skipRestTimerIfNeeded(in: app)
        finishWorkoutAndOpenShareCard(in: app)
        selectShareCardPRIfAvailable(in: app)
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

    @MainActor
    private func revealPrevColumn(in app: XCUIApplication) {
        if prevColumnVisible(in: app) {
            return
        }
        scrollWorkoutLogger(in: app, revealBelow: true)
        if prevColumnVisible(in: app) {
            return
        }
        scrollWorkoutLogger(in: app, revealBelow: false)
    }

    @MainActor
    private func prevColumnVisible(in app: XCUIApplication) -> Bool {
        if app.staticTexts["Prev"].waitForExistence(timeout: 4) {
            return true
        }
        if app.descendants(matching: .any)["fitlog.workout.prev.set.1"].waitForExistence(timeout: 3) {
            return true
        }
        return app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@ OR label BEGINSWITH %@", "Previous", "Previous set")
        ).firstMatch.waitForExistence(timeout: 2)
    }

    @MainActor
    private func checkOffCurrentSet(in app: XCUIApplication) {
        fillDraftIfNeeded(in: app, weight: "185", reps: "8")
        dismissKeyboard(in: app)
        var logSet = hittableLogSetButton(in: app)
        if !logSet.waitForExistence(timeout: 4) {
            scrollWorkoutLogger(in: app, revealBelow: true)
            logSet = hittableLogSetButton(in: app)
        }
        XCTAssertTrue(logSet.waitForExistence(timeout: 8), "Log set checkmark should exist")
        if !logSet.isEnabled {
            fillDraftIfNeeded(in: app, weight: "185", reps: "8")
            dismissKeyboard(in: app)
            logSet = hittableLogSetButton(in: app)
        }
        XCTAssertTrue(logSet.isEnabled, "Log set should enable after weight and reps are entered")
        tapElement(logSet)
        settle(0.4)
    }

    @MainActor
    private func restTimerVisible(in app: XCUIApplication) -> Bool {
        if app.buttons["Skip rest"].firstMatch.waitForExistence(timeout: 8) {
            return true
        }
        if app.staticTexts["Rest"].waitForExistence(timeout: 2) {
            return true
        }
        return app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@ OR label CONTAINS %@", "Rest timer", "seconds remaining")
        ).firstMatch.waitForExistence(timeout: 2)
    }

    // MARK: - Beat 2

    @MainActor
    private func minimizeActiveWorkout(in app: XCUIApplication) {
        skipRestTimerIfNeeded(in: app)
        if app.tabBars.firstMatch.exists, !app.navigationBars["Current Workout"].exists {
            return
        }
        let nav = app.navigationBars["Current Workout"]
        if nav.exists {
            let start = nav.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            let end = start.withOffset(CGVector(dx: 0, dy: 420))
            start.press(forDuration: 0.05, thenDragTo: end)
            settle(0.8)
        }
        if app.navigationBars["Current Workout"].exists {
            app.swipeDown()
            settle(0.6)
        }
        if app.navigationBars["Current Workout"].exists {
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
        if app.staticTexts["High fatigue"].waitForExistence(timeout: 3) {
            return
        }
        for _ in 0..<5 {
            if app.staticTexts["High fatigue"].exists || swapToLegsAControl(in: app).exists {
                return
            }
            app.swipeUp()
            settle(0.25)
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
        let resume = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS[c] %@", "Workout in progress")
        ).firstMatch
        if resume.waitForExistence(timeout: 6) {
            tapElement(resume)
        }
        if app.buttons["Log Sets"].firstMatch.waitForExistence(timeout: 3) {
            tapElement(app.buttons["Log Sets"].firstMatch)
        }
        XCTAssertTrue(
            waitForActiveWorkoutLogger(in: app, timeout: 12),
            "Beat 3 should resume the in-progress Push A logger"
        )
        focusExercise(named: "Barbell Bench Press", in: app)
    }

    @MainActor
    private func logPRBenchSet(in app: XCUIApplication) {
        fillDraftIfNeeded(in: app, weight: "225", reps: "5")
        dismissKeyboard(in: app)
        var logSet = hittableLogSetButton(in: app)
        if !logSet.waitForExistence(timeout: 4) {
            scrollWorkoutLogger(in: app, revealBelow: true)
            logSet = hittableLogSetButton(in: app)
        }
        XCTAssertTrue(logSet.waitForExistence(timeout: 8), "Log set should exist for the PR bench set")
        if !logSet.isEnabled {
            fillDraftIfNeeded(in: app, weight: "225", reps: "5")
            dismissKeyboard(in: app)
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
        if app.navigationBars["Current Workout"].waitForExistence(timeout: 1) {
            return finishWorkoutExists(in: app, timeout: 4)
                || app.navigationBars["Current Workout"].exists
        }
        let logSets = app.buttons["Log Sets"].firstMatch
        if logSets.waitForExistence(timeout: 2) {
            tapElement(logSets)
            return finishWorkoutExists(in: app, timeout: 8)
                || app.navigationBars["Current Workout"].waitForExistence(timeout: 4)
        }
        return false
    }

    @MainActor
    private func finishWorkoutExists(in app: XCUIApplication, timeout: TimeInterval) -> Bool {
        app.navigationBars["Current Workout"].buttons["Finish workout"].firstMatch.waitForExistence(timeout: timeout)
            || app.buttons["Finish workout"].firstMatch.waitForExistence(timeout: 1)
    }

    @MainActor
    private func fillDraftIfNeeded(in app: XCUIApplication, weight: String, reps: String) {
        skipRestTimerIfNeeded(in: app)
        var weightField = hittableDraftField(in: app, placeholder: "Wt")
        if !weightField.waitForExistence(timeout: 4) {
            scrollWorkoutLogger(in: app, revealBelow: true)
            weightField = hittableDraftField(in: app, placeholder: "Wt")
        }
        XCTAssertTrue(weightField.waitForExistence(timeout: 4), "Weight field should exist")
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
        for _ in 0..<4 {
            field.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
            if fieldShows(field, value: value) {
                return
            }
            let current = normalizedFieldValue(field)
            let deleteCount = max(current.count + 8, 16)
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: deleteCount))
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
        let list: XCUIElement
        if app.collectionViews.firstMatch.exists {
            list = app.collectionViews.firstMatch
        } else if app.tables.firstMatch.exists {
            list = app.tables.firstMatch
        } else {
            list = app
        }
        if revealBelow {
            list.swipeUp()
        } else {
            list.swipeDown()
        }
        settle(0.35)
    }

    @MainActor
    private func skipRestTimerIfNeeded(in app: XCUIApplication) {
        let skip = app.buttons["Skip rest"].firstMatch
        guard skip.exists else { return }
        if FitLogUITestSupport.isSafelyHittable(skip, in: app) {
            tapElement(skip)
        } else if FitLogUITestSupport.hasOnScreenFrame(skip, in: app) {
            skip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        } else {
            return
        }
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
            _ = tapFirstHittableIfPresent(
                in: app,
                matching: NSPredicate(format: "label == %@", "Skip"),
                timeout: 1
            )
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
        XCTAssertTrue(
            FitLogUITestSupport.hasOnScreenFrame(card, in: app)
                || card.waitForExistence(timeout: 2),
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
    }

    @MainActor
    private func tapFinishWorkout(in app: XCUIApplication) {
        let nav = app.navigationBars["Current Workout"]
        let labeled = nav.buttons["Finish workout"].firstMatch
        if labeled.waitForExistence(timeout: 6) {
            tapElement(labeled)
            return
        }
        let titled = nav.buttons["Finish"].firstMatch
        if titled.waitForExistence(timeout: 2) {
            tapElement(titled)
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
        if element.isHittable {
            element.tap()
        } else {
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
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

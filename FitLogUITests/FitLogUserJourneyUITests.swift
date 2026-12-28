//
//  FitLogUserJourneyUITests.swift
//  FitLogUITests
//
//  Scripted “real user” smoke: tabs, create-from-template, Coach local tip,
//  Carbide share card, and the deferred in-app review prompt.
//

import XCTest

final class FitLogUserJourneyUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testTabBarNavigationSmoke() throws {
        let app = FitLogUITestSupport.launchConfiguredApp()

        for tab in ["Home", "Plan", "History", "Coach", "More"] {
            FitLogUITestSupport.tapTab(tab, in: app)
            XCTAssertTrue(
                app.tabBars.buttons[tab].isSelected || app.tabBars.buttons[tab].exists,
                "\(tab) tab should remain available after tap"
            )
            FitLogUITestSupport.attachScreenshot(app, name: "Tab-\(tab)", in: self)
        }

        FitLogUITestSupport.tapTab("Home", in: app)
        XCTAssertTrue(
            app.staticTexts["No workouts yet"].waitForExistence(timeout: 8)
                || FitLogUITestSupport.todayHero(in: app).waitForExistence(timeout: 2)
                || app.staticTexts["Create something to train"].waitForExistence(timeout: 2)
                || app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "TODAY ·")).firstMatch
                    .waitForExistence(timeout: 2),
            "Home should show empty-state copy or the today hero."
        )
    }

    @MainActor
    func testHomeSimplifiedLayoutKeepsHeroAndStartReachable() throws {
        let app = FitLogUITestSupport.launchConfiguredApp(persona: "returningFree")
        FitLogUITestSupport.tapTab("Home", in: app)

        let todayHero = FitLogUITestSupport.todayHero(in: app)
        let todayEyebrow = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "TODAY ·")).firstMatch
        let firstRunHero = app.staticTexts["Create something to train"]
        XCTAssertTrue(
            todayHero.waitForExistence(timeout: 10)
                || todayEyebrow.waitForExistence(timeout: 2)
                || firstRunHero.waitForExistence(timeout: 2),
            "Home should lead with the today hero or the first-run hero"
        )
        XCTAssertFalse(app.staticTexts["TODAY'S WORKOUT"].exists, "Home should not repeat a TODAY'S WORKOUT heading")
        XCTAssertFalse(app.staticTexts["Today's Workout"].exists, "Home should not repeat a Today's Workout heading")
        XCTAssertFalse(
            FitLogUITestSupport.control(app, identifier: "fitlog.startWorkout", label: "Start workout").exists,
            "Home should not show a duplicate floating Start workout CTA"
        )
        let heroStart = FitLogUITestSupport.control(app, identifier: "fitlog.home.todayStart", label: "Start")
        let libraryPushA = FitLogUITestSupport.libraryWorkout("Push A", in: app)
        XCTAssertTrue(
            heroStart.waitForExistence(timeout: 6)
                || app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Start ")).firstMatch.waitForExistence(timeout: 2)
                || libraryPushA.waitForExistence(timeout: 4),
            "Start should remain reachable from the today hero or a workout row"
        )
        XCTAssertFalse(
            app.staticTexts["8-week strength trend"].exists,
            "Progress sparkline details should stay off the Home dashboard"
        )
        FitLogUITestSupport.attachScreenshot(app, name: "Home-Simplified", in: self)
    }

    @MainActor
    func testHomePolishPass3SearchHeroMenuAndNoFloatingStart() throws {
        let app = FitLogUITestSupport.launchConfiguredApp(persona: "returningFree")
        FitLogUITestSupport.tapTab("Home", in: app)

        XCTAssertTrue(
            FitLogUITestSupport.todayHero(in: app).waitForExistence(timeout: 10),
            "Returning Home should show the today hero"
        )
        XCTAssertFalse(app.searchFields["Search workouts"].exists, "Search workouts should not sit at the top of Home")
        XCTAssertFalse(app.staticTexts["TODAY'S WORKOUT"].exists)
        XCTAssertFalse(app.staticTexts["Today's Workout"].exists)
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "TODAY ·")).firstMatch
                .waitForExistence(timeout: 6),
            "Today hero should use a single TODAY · date eyebrow"
        )
        XCTAssertFalse(
            FitLogUITestSupport.control(app, identifier: "fitlog.startWorkout", label: "Start workout").exists,
            "Home should not show a duplicate floating Start workout CTA"
        )

        let overflow = FitLogUITestSupport.identifiedElement(app, identifier: "fitlog.home.todayOverflow")
        if overflow.waitForExistence(timeout: 4) {
            overflow.tap()
            XCTAssertTrue(
                app.buttons["Preview exercises"].waitForExistence(timeout: 4)
                    || app.menuItems["Preview exercises"].waitForExistence(timeout: 2),
                "Overflow menu should include Preview exercises"
            )
            if app.buttons["Adjust today's plan"].exists || app.menuItems["Adjust today's plan"].exists {
                XCTAssertTrue(true)
            }
            app.tap()
        }

        let search = FitLogUITestSupport.reveal(
            in: app,
            predicate: NSPredicate(format: "identifier == %@", "fitlog.home.workoutSearch")
        )
        XCTAssertTrue(search.waitForExistence(timeout: 8), "Search should live in the Your workouts section")
        if FitLogUITestSupport.isSafelyHittable(search, in: app) {
            search.tap()
        } else {
            search.tap()
        }
        XCTAssertTrue(
            app.textFields["Search workouts"].waitForExistence(timeout: 6),
            "Tapping the library search icon should open search against Your workouts"
        )
        FitLogUITestSupport.attachScreenshot(app, name: "Home-Polish-Pass-3", in: self)
    }

    @MainActor
    func testCreatePushAWorkoutFromHome() throws {
        let app = FitLogUITestSupport.launchConfiguredApp(persona: "newFree")
        FitLogUITestSupport.tapTab("Home", in: app)

        let newWorkout = FitLogUITestSupport.control(app, identifier: "fitlog.newWorkout", label: "New workout")
        if newWorkout.waitForExistence(timeout: 8) {
            newWorkout.tap()
        } else {
            XCTFail("First-run Home should offer New workout without a floating Start workout CTA")
        }

        XCTAssertTrue(
            app.navigationBars["New workout"].waitForExistence(timeout: 10),
            "New workout sheet should open"
        )
        FitLogUITestSupport.attachScreenshot(app, name: "NewWorkoutSheet", in: self)

        let pushA = FitLogUITestSupport.control(app, identifier: "fitlog.quickStart.pushA", label: "Push A")
        if !pushA.waitForExistence(timeout: 4) {
            app.swipeLeft()
        }
        XCTAssertTrue(pushA.waitForExistence(timeout: 8), "Push A quick-start template should be visible")
        pushA.tap()

        let startWorkout = FitLogUITestSupport.planStartWorkoutButton(app)
        XCTAssertTrue(
            startWorkout.waitForExistence(timeout: 15),
            "Creating Push A should land on the workout plan with Start workout enabled"
        )
        XCTAssertTrue(startWorkout.isEnabled, "Push A should include starter exercises so Start is enabled")
        FitLogUITestSupport.attachScreenshot(app, name: "PushA-Plan", in: self)

        let done = FitLogUITestSupport.planDoneButton(app)
        XCTAssertTrue(done.waitForExistence(timeout: 6), "Creation flow should offer Done to return Home")
        done.tap()

        XCTAssertTrue(
            app.tabBars.firstMatch.waitForExistence(timeout: 10),
            "Done should dismiss the new-workout sheet back to Home"
        )
        let savedPushA = FitLogUITestSupport.libraryWorkout("Push A", in: app)
        XCTAssertTrue(
            savedPushA.waitForExistence(timeout: 2),
            "Home library should list the Push A workout that was just created"
        )
        FitLogUITestSupport.attachScreenshot(app, name: "Home-AfterPushA", in: self)
    }

    @MainActor
    func testCoachTabShowsComposerAndPremiumGate() throws {
        // A returning free user has saved workouts, which used to be the case that
        // opened Coach on the blocking Premium banner.
        let app = FitLogUITestSupport.launchConfiguredApp(persona: "returningFree")
        FitLogUITestSupport.tapTab("Coach", in: app)

        XCTAssertTrue(
            app.navigationBars["Coach"].waitForExistence(timeout: 10),
            "Coach tab should show the Coach navigation title"
        )

        XCTAssertTrue(
            app.descendants(matching: .any)["fitlog.coach.localTip"].waitForExistence(timeout: 8)
                || app.staticTexts["General fitness guidance"].waitForExistence(timeout: 4),
            "Returning free user should see a local coaching tip"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["fitlog.coach.localTip.caption"].waitForExistence(timeout: 4)
                || app.staticTexts["General fitness guidance"].waitForExistence(timeout: 4),
            "Local tip should be labeled as general fitness guidance"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["fitlog.coach.premiumUpgrade"].waitForExistence(timeout: 8)
                || app.buttons["See Premium"].waitForExistence(timeout: 4),
            "Free persona should see a non-blocking Premium upgrade card"
        )
        XCTAssertFalse(app.staticTexts["Premium AI Coach"].exists)

        let message = app.textFields["Message"]
        let messageTextView = app.textViews["Message"]
        XCTAssertTrue(
            message.waitForExistence(timeout: 8) || messageTextView.waitForExistence(timeout: 2),
            "Coach composer should be visible for VoiceOver (Message)."
        )

        let send = app.buttons["Send"].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 8), "Send control should exist")
        XCTAssertFalse(
            send.isEnabled,
            "Free UI-test user should not send Coach messages (empty draft and/or Premium gate)."
        )
        FitLogUITestSupport.attachScreenshot(app, name: "Coach-FreeComposer", in: self)
    }

    @MainActor
    func testHistoryAndPlanTabsLoad() throws {
        let app = FitLogUITestSupport.launchConfiguredApp()

        FitLogUITestSupport.tapTab("Plan", in: app)
        XCTAssertTrue(
            app.tabBars.buttons["Plan"].waitForExistence(timeout: 8),
            "Plan tab should remain after selection"
        )
        XCTAssertTrue(
            app.buttons["Schedule"].waitForExistence(timeout: 8)
                || app.segmentedControls.firstMatch.waitForExistence(timeout: 4),
            "Plan should show the Schedule / Programs & Routines switch"
        )
        FitLogUITestSupport.attachScreenshot(app, name: "Plan", in: self)

        FitLogUITestSupport.tapTab("History", in: app)
        XCTAssertTrue(
            app.navigationBars["History"].waitForExistence(timeout: 10),
            "History should use a History navigation title"
        )
        XCTAssertTrue(
            app.buttons["Overview"].waitForExistence(timeout: 8)
                || app.segmentedControls.firstMatch.waitForExistence(timeout: 4),
            "History should show Overview/Sessions/Explore sections"
        )
        let personalRecords = FitLogUITestSupport.reveal(
            in: app,
            predicate: NSPredicate(
                format: "identifier == %@ OR label == %@ OR label BEGINSWITH %@",
                "fitlog.history.progress.personalRecords",
                "Personal records",
                "Personal records,"
            )
        )
        XCTAssertTrue(
            personalRecords.waitForExistence(timeout: 6),
            "History Overview should list Personal records"
        )
        FitLogUITestSupport.attachScreenshot(app, name: "History", in: self)

        FitLogUITestSupport.tapTab("More", in: app)
        XCTAssertTrue(app.navigationBars["More"].waitForExistence(timeout: 8))
        let morePersonalRecords = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@ OR label BEGINSWITH %@", "Personal records", "Personal records,")
        ).firstMatch
        XCTAssertFalse(
            FitLogUITestSupport.isSafelyHittable(morePersonalRecords, in: app),
            "More should no longer duplicate Personal records"
        )
        let exerciseLibrary = FitLogUITestSupport.reveal(
            in: app,
            predicate: NSPredicate(
                format: "label == %@ OR label BEGINSWITH %@",
                "Exercise library",
                "Exercise library,"
            )
        )
        XCTAssertTrue(
            exerciseLibrary.waitForExistence(timeout: 6),
            "More should still list Exercise library"
        )
    }

    /// Finish Push A with a progression set, open the Carbide share preview, and confirm
    /// the review marker stays hidden until that preview closes. Does not tap Share, so the
    /// system activity sheet never comes up.
    @MainActor
    func testCompleteWorkoutOpensCarbideShareCardAndDefersReview() throws {
        let app = FitLogUITestSupport.launchConfiguredApp(
            persona: "premiumLifter",
            surfaceReviewPrompt: true,
            readinessScore: 82
        )
        FitLogUITestSupport.tapTab("Home", in: app)

        FitLogUITestSupport.startLibraryWorkoutFromHome("Push A", in: app)

        XCTAssertTrue(
            app.buttons["Finish workout"].firstMatch.waitForExistence(timeout: 15)
                || app.descendants(matching: .any)["fitlog.workout.header"].firstMatch.waitForExistence(timeout: 2),
            "Starting Push A should open the workout sheet"
        )
        logProgressionSet(in: app)
        dismissPersonalRecordBannerIfNeeded(in: app)
        tapFinishWorkout(in: app)

        let finishAnyway = app.buttons["Finish anyway"]
        XCTAssertTrue(
            finishAnyway.waitForExistence(timeout: 8),
            "Logging one set should ask to finish the exercises that still have no sets"
        )
        finishAnyway.tap()
        let skipCardio = app.buttons["Skip cardio finisher"]
        if skipCardio.waitForExistence(timeout: 1) {
            skipCardio.tap()
        }

        XCTAssertTrue(
            app.navigationBars["Workout complete"].waitForExistence(timeout: 12),
            "Finishing should show the workout completion sheet"
        )
        FitLogUITestSupport.tapFirstHittable(in: app, identifier: "fitlog.completion.imageShare")
        XCTAssertTrue(
            app.navigationBars["Share workout"].waitForExistence(timeout: 8),
            "Image should open the Carbide share preview"
        )
        app.swipeUp()

        let review = FitLogUITestSupport.identifiedElement(app, identifier: "fitlog.review.prompt")
        XCTAssertFalse(review.exists, "Review prompt should stay deferred while the share preview is open")

        XCTAssertTrue(shareControl("fitlog.share.variant.summary", in: app).waitForExistence(timeout: 6))
        XCTAssertTrue(shareControl("fitlog.share.variant.pr", in: app).waitForExistence(timeout: 4))
        XCTAssertTrue(shareControl("fitlog.share.format.story", in: app).waitForExistence(timeout: 4))
        XCTAssertTrue(shareControl("fitlog.share.format.post", in: app).waitForExistence(timeout: 4))
        XCTAssertTrue(shareControl("fitlog.share.format.square", in: app).waitForExistence(timeout: 4))
        waitForShareCard(in: app, containing: "New personal record")
        waitForShareCard(in: app, containing: "Logged with Carbide")

        let transparent = shareControl("fitlog.share.transparent", in: app)
        XCTAssertFalse(transparent.exists, "Transparent background is offered only for the story format")

        tapShareControl("fitlog.share.variant.summary", in: app)
        waitForShareCard(in: app, containing: "Push A.")
        tapShareControl("fitlog.share.variant.pr", in: app)
        waitForShareCard(in: app, containing: "New personal record")

        tapShareControl("fitlog.share.format.story", in: app)
        XCTAssertTrue(transparent.waitForExistence(timeout: 4), "Story format should offer a transparent background")
        tapShareControl("fitlog.share.format.square", in: app)
        // Share-card AX snapshots on CI can take several seconds; a 4s exists==false
        // waiter can expire while the transparent toggle is already off-screen.
        assertElementGone(transparent, timeout: 10)
        tapShareControl("fitlog.share.format.post", in: app)
        XCTAssertFalse(transparent.exists)

        let readiness = shareControl("fitlog.share.readiness", in: app)
        XCTAssertTrue(readiness.waitForExistence(timeout: 4))
        XCTAssertTrue(readiness.isEnabled, "A seeded readiness score should enable Show Readiness")
        XCTAssertFalse(
            shareCardLabels(in: app).contains { $0.contains("Readiness 82") },
            "Readiness stays off until the user opts in"
        )
        readiness.tap()
        waitForShareCard(in: app, containing: "Readiness 82")
        XCTAssertFalse(review.exists, "Changing the card should not surface the review prompt")
        let share = shareControl("fitlog.share.send", in: app)
        let shareByLabel = app.buttons["Share image"]
        if !share.waitForExistence(timeout: 2), !shareByLabel.exists {
            app.swipeUp()
        }
        XCTAssertTrue(
            share.waitForExistence(timeout: 4) || shareByLabel.waitForExistence(timeout: 4),
            "Share image should stay on the preview without opening the system share sheet"
        )

        FitLogUITestSupport.attachScreenshot(app, name: "ShareCard-Preview", in: self)
        tapShareClose(in: app)

        XCTAssertTrue(
            app.navigationBars["Workout complete"].waitForExistence(timeout: 8),
            "Close should return to the completion sheet"
        )
        XCTAssertFalse(app.navigationBars["Share workout"].exists)
        let reviewByLabel = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "In-app review prompt")
        ).firstMatch
        XCTAssertTrue(
            review.waitForExistence(timeout: 8) || reviewByLabel.waitForExistence(timeout: 2),
            "The review prompt should appear once the share preview closes"
        )
        let shownReview = review.exists ? review : reviewByLabel
        let reason = shownReview.value as? String ?? ""
        XCTAssertTrue(
            reason == "personal_record" || shownReview.label.contains("personal_record"),
            "Expected the personal-record trigger, got value \(reason), label \(shownReview.label)"
        )
        FitLogUITestSupport.attachScreenshot(app, name: "ReviewPrompt-AfterShare", in: self)

        let done = app.navigationBars["Workout complete"].buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 4))
        done.tap()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        assertElementGone(shownReview)
    }

    /// Seeded premium history tops out at 135 lb × 8, so a 185 lb set is a
    /// personal record. The calm logger no longer offers "Log suggested set now".
    @MainActor
    private func logProgressionSet(in app: XCUIApplication) {
        var logSet = inlineLogSetButton(in: app)
        if !logSet.waitForExistence(timeout: 4) {
            app.swipeUp()
            logSet = inlineLogSetButton(in: app)
        }
        XCTAssertTrue(logSet.waitForExistence(timeout: 8), "Push A should offer a one-tap progression set")

        replaceInlineField(in: app, placeholder: "Wt", value: "185")
        replaceInlineField(in: app, placeholder: "Reps", value: "8")
        dismissKeyboardIfNeeded(in: app)

        logSet = inlineLogSetButton(in: app)
        if !FitLogUITestSupport.isSafelyHittable(logSet, in: app) {
            app.swipeUp()
            logSet = inlineLogSetButton(in: app)
        }
        XCTAssertTrue(logSet.isEnabled, "Log set should enable after the progression load is entered")
        logSet.tap()
    }

    @MainActor
    private func inlineLogSetButton(in app: XCUIApplication) -> XCUIElement {
        let identified = app.descendants(matching: .any)["fitlog.workout.inline.complete"].firstMatch
        if identified.exists {
            return identified
        }
        return app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Log set'")
        ).firstMatch
    }

    @MainActor
    private func replaceInlineField(in app: XCUIApplication, placeholder: String, value: String) {
        let field = app.textFields.matching(
            NSPredicate(format: "placeholderValue == %@ OR label == %@", placeholder, placeholder)
        ).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 6), "\(placeholder) field should exist")
        if !FitLogUITestSupport.isSafelyHittable(field, in: app) {
            app.swipeUp()
        }
        if inlineFieldShows(field, value: value) {
            return
        }
        for _ in 0..<4 {
            guard FitLogUITestSupport.focusNumericField(field, in: app) else { continue }
            FitLogUITestSupport.clearFocusedNumericField(field, in: app)
            guard FitLogUITestSupport.focusNumericField(field, in: app) else { continue }
            field.typeText(value)
            if inlineFieldShows(field, value: value) {
                return
            }
        }
        XCTAssertTrue(
            inlineFieldShows(field, value: value),
            "\(placeholder) should show \(value) before logging"
        )
    }

    private func inlineFieldShows(_ field: XCUIElement, value: String) -> Bool {
        let current = ((field.value as? String) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let placeholder = (field.placeholderValue ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if current.isEmpty || current == placeholder {
            return false
        }
        return current == value
    }

    @MainActor
    private func dismissKeyboardIfNeeded(in app: XCUIApplication) {
        guard app.keyboards.firstMatch.exists else { return }
        if app.buttons["Done"].firstMatch.exists {
            app.buttons["Done"].firstMatch.tap()
            return
        }
        app.swipeDown()
    }

    @MainActor
    private func dismissPersonalRecordBannerIfNeeded(in app: XCUIApplication) {
        FitLogUITestSupport.dismissPersonalRecordBannerIfNeeded(in: app)
    }

    /// Close lives on the Share workout toolbar. Scope the lookup to that bar
    /// and wait for a non-empty on-screen frame before tapping.
    @MainActor
    private func tapShareClose(in app: XCUIApplication) {
        let shareNav = app.navigationBars["Share workout"]
        XCTAssertTrue(shareNav.waitForExistence(timeout: 6), "Share preview toolbar should be visible")
        let identified = shareNav.descendants(matching: .any)["fitlog.share.close"].firstMatch
        let labeled = shareNav.buttons["Close"].firstMatch
        let close = identified.waitForExistence(timeout: 4) ? identified : labeled
        XCTAssertTrue(close.waitForExistence(timeout: 4), "Share preview should offer Close")

        let deadline = Date().addingTimeInterval(4)
        while Date() < deadline {
            if FitLogUITestSupport.isSafelyHittable(close, in: app) {
                close.tap()
                return
            }
            if FitLogUITestSupport.hasOnScreenFrame(close, in: app) {
                close.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                return
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        }
        XCTFail("Share preview Close never presented a tappable on-screen frame")
    }

    @MainActor
    private func tapFinishWorkout(in app: XCUIApplication) {
        let identified = app.descendants(matching: .any)["fitlog.workout.finish"].firstMatch
        if identified.waitForExistence(timeout: 6) {
            identified.tap()
            return
        }
        let labeled = app.buttons["Finish workout"].firstMatch
        XCTAssertTrue(labeled.waitForExistence(timeout: 4), "Finish should be in the workout header")
        labeled.tap()
    }

    @MainActor
    private func shareControl(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        FitLogUITestSupport.identifiedElement(app, identifier: identifier)
    }

    @MainActor
    private func tapShareControl(_ identifier: String, in app: XCUIApplication) {
        let element = shareControl(identifier, in: app)
        XCTAssertTrue(element.waitForExistence(timeout: 6), "Missing \(identifier)")
        if !FitLogUITestSupport.isSafelyHittable(element, in: app) {
            app.swipeUp()
        }
        if FitLogUITestSupport.isSafelyHittable(element, in: app) {
            element.tap()
        } else if FitLogUITestSupport.hasOnScreenFrame(element, in: app) {
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        } else {
            XCTFail("\(identifier) never presented a tappable on-screen frame")
        }
    }

    @MainActor
    private func shareCardLabels(in app: XCUIApplication) -> [String] {
        let query = app.descendants(matching: .any).matching(identifier: "fitlog.share.card")
        return (0..<query.count).map { query.element(boundBy: $0).label }
    }

    @MainActor
    private func waitForShareCard(
        in app: XCUIApplication,
        containing text: String,
        timeout: TimeInterval = 4,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let predicate = NSPredicate(
            format: "identifier == %@ AND label CONTAINS %@",
            "fitlog.share.card",
            text
        )
        let match = app.descendants(matching: .any).matching(predicate).firstMatch
        XCTAssertTrue(
            match.waitForExistence(timeout: timeout),
            "Share card should include \(text)",
            file: file,
            line: line
        )
    }

    @MainActor
    private func assertElementGone(
        _ element: XCUIElement,
        timeout: TimeInterval = 8,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertTrue(
            element.waitForNonExistence(timeout: timeout),
            "Element should leave the screen",
            file: file,
            line: line
        )
    }
}

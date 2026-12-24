//
//  FitLogSimulatedUserUITests.swift
//  FitLogUITests
//
//  One XCUITest per catalog persona. Together these are N=5 sequential simulated users.
//  Run: scripts/run-simulated-users.sh
//

import XCTest

final class FitLogSimulatedUserUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testNewFreeCreatesFirstWorkout() throws {
        let app = FitLogUITestSupport.launchConfiguredApp(persona: "newFree")
        FitLogUITestSupport.tapTab("Home", in: app)

        XCTAssertTrue(
            app.staticTexts["No workouts yet"].waitForExistence(timeout: 10),
            "New free user should see the empty Home library"
        )

        let newWorkout = FitLogUITestSupport.control(app, identifier: "fitlog.newWorkout", label: "New workout")
        XCTAssertTrue(newWorkout.waitForExistence(timeout: 8), "Empty Home should offer New workout")
        newWorkout.tap()

        XCTAssertTrue(app.navigationBars["New workout"].waitForExistence(timeout: 10))
        let pushA = FitLogUITestSupport.control(app, identifier: "fitlog.quickStart.pushA", label: "Push A")
        if !pushA.waitForExistence(timeout: 4) {
            app.swipeLeft()
        }
        XCTAssertTrue(pushA.waitForExistence(timeout: 8), "Push A template should be visible")
        pushA.tap()

        let startWorkout = FitLogUITestSupport.planStartWorkoutButton(app)
        XCTAssertTrue(startWorkout.waitForExistence(timeout: 15))
        XCTAssertTrue(startWorkout.isEnabled)
        let done = FitLogUITestSupport.planDoneButton(app)
        XCTAssertTrue(done.waitForExistence(timeout: 6))
        done.tap()
        let savedPushA = FitLogUITestSupport.libraryWorkout("Push A", in: app)
        XCTAssertTrue(savedPushA.waitForExistence(timeout: 2))

        FitLogUITestSupport.tapTab("Coach", in: app)
        XCTAssertTrue(
            app.descendants(matching: .any)["fitlog.coach.localTip"].waitForExistence(timeout: 8)
                || app.staticTexts["Log your first workout"].waitForExistence(timeout: 4),
            "New free user should see a local coaching tip"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["fitlog.coach.premiumUpgrade"].waitForExistence(timeout: 8)
                || app.staticTexts["Go deeper with Premium"].waitForExistence(timeout: 4),
            "New free user should see a non-blocking Premium upgrade card"
        )
        XCTAssertFalse(app.staticTexts["Premium AI Coach"].exists)
        FitLogUITestSupport.attachScreenshot(app, name: "newFree-CoachLocalTip", in: self)
    }

    @MainActor
    func testReturningFreeStartsRecentAndHistoryGate() throws {
        let app = FitLogUITestSupport.launchConfiguredApp(persona: "returningFree")
        FitLogUITestSupport.tapTab("Home", in: app)

        XCTAssertTrue(
            FitLogUITestSupport.libraryWorkout("Push A", in: app).waitForExistence(timeout: 2),
            "Returning free user should already have Push A in the library"
        )
        XCTAssertFalse(app.staticTexts["No workouts yet"].exists)

        let heroStart = FitLogUITestSupport.identifiedElement(app, identifier: "fitlog.home.todayStart")
        XCTAssertTrue(
            heroStart.waitForExistence(timeout: 6)
                || FitLogUITestSupport.libraryWorkout("Push A", in: app).waitForExistence(timeout: 4),
            "Start should remain reachable from the today hero or a library row"
        )
        XCTAssertFalse(
            FitLogUITestSupport.control(app, identifier: "fitlog.startWorkout", label: "Start workout").exists,
            "Home should not show a duplicate floating Start workout CTA"
        )
        FitLogUITestSupport.attachScreenshot(app, name: "returningFree-HomeStart", in: self)

        FitLogUITestSupport.tapTab("History", in: app)
        XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 10))
        let thirtyDayPill = FitLogUITestSupport.identifiedElement(app, identifier: "fitlog.history.timeframe.30d")
        XCTAssertTrue(
            thirtyDayPill.waitForExistence(timeout: 8),
            "Free user should see the 30-day History timeframe"
        )
        let lockedRange = FitLogUITestSupport.identifiedElement(app, identifier: "fitlog.history.timeframe.3m")
        XCTAssertTrue(
            lockedRange.waitForExistence(timeout: 8),
            "Free user should see 3M as a Premium History timeframe"
        )
        lockedRange.tap()
        XCTAssertTrue(
            app.buttons["Restore purchases"].waitForExistence(timeout: 10)
                || app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Premium'")).firstMatch.waitForExistence(timeout: 4),
            "Choosing a Premium history range should present the paywall"
        )
        FitLogUITestSupport.attachScreenshot(app, name: "returningFree-HistoryPaywall", in: self)
    }

    @MainActor
    func testPremiumLifterSeesActiveSubscription() throws {
        let app = FitLogUITestSupport.launchConfiguredApp(persona: "premiumLifter")
        FitLogUITestSupport.tapTab("Home", in: app)
        XCTAssertTrue(FitLogUITestSupport.libraryWorkout("Push A", in: app).waitForExistence(timeout: 2))

        FitLogUITestSupport.tapTab("History", in: app)
        XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 10))
        let threeMonthPill = FitLogUITestSupport.identifiedElement(app, identifier: "fitlog.history.timeframe.3m")
        XCTAssertTrue(
            threeMonthPill.waitForExistence(timeout: 8),
            "Premium lifter should see the unlocked 3-month History timeframe"
        )
        threeMonthPill.tap()
        XCTAssertFalse(
            app.buttons["Restore purchases"].waitForExistence(timeout: 2),
            "Premium lifter should open 3M without the paywall"
        )

        FitLogUITestSupport.tapTab("More", in: app)
        let subscription = app.buttons["Subscription"]
        XCTAssertTrue(subscription.waitForExistence(timeout: 8))
        subscription.tap()
        XCTAssertTrue(
            app.staticTexts["Active"].waitForExistence(timeout: 10)
                || app.otherElements["Premium status, Active"].waitForExistence(timeout: 4),
            "Premium persona should show Active subscription status"
        )
        FitLogUITestSupport.attachScreenshot(app, name: "premiumLifter-Subscription", in: self)
    }

    @MainActor
    func testCardioHobbyistSeesZone2Workout() throws {
        let app = FitLogUITestSupport.launchConfiguredApp(persona: "cardioHobbyist")
        FitLogUITestSupport.tapTab("Home", in: app)
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Zone 2'")).firstMatch.waitForExistence(timeout: 12),
            "Cardio hobbyist should have the Zone 2 template workout on Home"
        )
        FitLogUITestSupport.attachScreenshot(app, name: "cardioHobbyist-Home", in: self)
    }

    @MainActor
    func testPlanFollowerSeesTodaysPushA() throws {
        let app = FitLogUITestSupport.launchConfiguredApp(persona: "planFollower")
        FitLogUITestSupport.tapTab("Plan", in: app)
        XCTAssertTrue(
            app.buttons["Schedule"].waitForExistence(timeout: 8)
                || app.segmentedControls.firstMatch.waitForExistence(timeout: 4),
            "Plan should open on the Schedule segment"
        )
        XCTAssertTrue(
            app.staticTexts["Push A"].waitForExistence(timeout: 12)
                || app.buttons["Start workout"].waitForExistence(timeout: 6),
            "Plan follower should see today's assigned Push A (or Start workout) on Plan"
        )
        FitLogUITestSupport.attachScreenshot(app, name: "planFollower-Plan", in: self)
    }
}

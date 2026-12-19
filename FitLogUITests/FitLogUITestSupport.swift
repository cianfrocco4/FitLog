//
//  FitLogUITestSupport.swift
//  FitLogUITests
//
//  Shared launch configuration and query helpers for simulator UI tests.
//

import XCTest

enum FitLogUITestSupport {

    /// Call before `launch()`. Skips Apple credential checks and notification prompts in the app.
    /// Always resets the on-disk store so tests do not leak workouts between launches.
    /// - Parameter skipOnboarding: Pass `false` to exercise the first-run onboarding UI.
    /// - Parameter forceOnboarding: Reset first-run flags so onboarding appears even after other tests.
    static func configure(
        _ app: XCUIApplication,
        persona: String? = nil,
        skipOnboarding: Bool = true,
        forceOnboarding: Bool = false,
        surfaceReviewPrompt: Bool = false,
        readinessScore: Int? = nil
    ) {
        app.launchArguments.append("-fitlog-ui-testing")
        app.launchArguments.append("-fitlog-ui-reset-store")
        app.launchEnvironment["FITLOG_UI_TESTING"] = "1"
        app.launchEnvironment["FITLOG_UI_RESET_STORE"] = "1"
        if skipOnboarding {
            app.launchArguments.append("-fitlog-skip-onboarding")
            app.launchEnvironment["FITLOG_SKIP_ONBOARDING"] = "1"
        }
        if forceOnboarding {
            app.launchArguments.append("-fitlog-force-onboarding")
        }
        if let persona {
            app.launchArguments.append(contentsOf: ["-fitlog-ui-persona", persona])
            app.launchEnvironment["FITLOG_UI_PERSONA"] = persona
        }
        if surfaceReviewPrompt {
            app.launchArguments.append("-fitlog-ui-surface-review")
            app.launchEnvironment["FITLOG_UI_SURFACE_REVIEW"] = "1"
        }
        if let readinessScore {
            let score = String(readinessScore)
            app.launchArguments.append(contentsOf: ["-fitlog-ui-readiness-score", score])
            app.launchEnvironment["FITLOG_UI_READINESS_SCORE"] = score
        }
    }

    @MainActor
    static func launchConfiguredApp(
        persona: String? = nil,
        skipOnboarding: Bool = true,
        forceOnboarding: Bool = false,
        surfaceReviewPrompt: Bool = false,
        readinessScore: Int? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> XCUIApplication {
        let app = XCUIApplication()
        configure(
            app,
            persona: persona,
            skipOnboarding: skipOnboarding,
            forceOnboarding: forceOnboarding,
            surfaceReviewPrompt: surfaceReviewPrompt,
            readinessScore: readinessScore
        )
        app.launch()
        if forceOnboarding || !skipOnboarding {
            return app
        }
        XCTAssertTrue(
            app.tabBars.firstMatch.waitForExistence(timeout: 30),
            "Main tab bar should appear after launch (UI test login bypass).",
            file: file,
            line: line
        )
        return app
    }

    @MainActor
    static func tapTab(_ name: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let tab = app.tabBars.buttons[name]
        XCTAssertTrue(tab.waitForExistence(timeout: 10), "\(name) tab should exist", file: file, line: line)
        tab.tap()
    }

    @MainActor
    static func attachScreenshot(_ app: XCUIApplication, name: String, in test: XCTestCase) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        test.add(attachment)
    }

    /// Element with this accessibility identifier, whatever control type the OS exposes.
    /// Card chrome and plain buttons on iOS 26 are often a generic node, not `XCUIElement.Button`.
    @MainActor
    static func identifiedElement(_ app: XCUIApplication, identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    /// Start control in the workout-plan toolbar.
    /// The Home `fitlog.startWorkout` button stays in the hierarchy behind the sheet and uses the same label.
    @MainActor
    static func planStartWorkoutButton(_ app: XCUIApplication) -> XCUIElement {
        app.navigationBars.buttons["Start workout"].firstMatch
    }

    /// Done control in the workout-plan toolbar during the create-from-template flow.
    @MainActor
    static func planDoneButton(_ app: XCUIApplication) -> XCUIElement {
        app.navigationBars.buttons["Done"].firstMatch
    }

    /// First element whose label or identifier matches, scrolling the screen between attempts.
    /// iOS 26 lists often omit off-screen rows from the accessibility tree until they scroll in.
    @MainActor
    static func reveal(
        in app: XCUIApplication,
        predicate: NSPredicate,
        swipes: Int = 5
    ) -> XCUIElement {
        let match = app.descendants(matching: .any).matching(predicate).firstMatch
        if match.waitForExistence(timeout: 2) {
            return match
        }
        let skipTour = app.buttons["spotlight.skip"]
        if skipTour.waitForExistence(timeout: 1) {
            skipTour.tap()
        }
        if match.waitForExistence(timeout: 1) {
            return match
        }
        for _ in 0..<swipes {
            app.swipeUp()
            if match.waitForExistence(timeout: 1) {
                return match
            }
        }
        return match
    }

    /// A saved workout row on Home. iOS 26 exposes the row as one element, not a static text of the name.
    @MainActor
    static func libraryWorkout(_ name: String, in app: XCUIApplication) -> XCUIElement {
        reveal(
            in: app,
            predicate: NSPredicate(
                format: "identifier == %@ OR label == %@ OR label BEGINSWITH %@ OR label BEGINSWITH %@",
                "fitlog.libraryWorkout.\(name)",
                name,
                name + ",",
                name + " "
            )
        )
    }

    /// True when the element is on-screen with a non-empty frame.
    /// XCTest fails the test if `isHittable` is queried on a zero-size or
    /// transitioning control (`Activation point invalid`).
    @MainActor
    static func hasOnScreenFrame(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        guard element.exists else { return false }
        let frame = element.frame
        guard frame.width >= 1, frame.height >= 1, !frame.isNull, !frame.isInfinite, !frame.isEmpty else {
            return false
        }
        return app.frame.intersects(frame)
    }

    /// `isHittable` only after the element has a usable on-screen frame.
    @MainActor
    static func isSafelyHittable(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        hasOnScreenFrame(element, in: app) && element.isHittable
    }

    /// Personal-record banner dismiss control. Prefer the stable identifier;
    /// fall back to the VoiceOver label used before the identifier shipped.
    @MainActor
    static func personalRecordDismissButton(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier == %@ OR label == %@",
                "fitlog.pr.dismiss",
                "Dismiss PR notification"
            )
        ).firstMatch
    }

    /// Dismiss the PR banner when it is safely tappable. If the overlay is
    /// still animating in, auto-dismissing, or already gone, wait it out.
    /// Never query `isHittable` on a zero-frame `xmark.circle.fill` button.
    @MainActor
    static func dismissPersonalRecordBannerIfNeeded(
        in app: XCUIApplication,
        appearanceTimeout: TimeInterval = 3
    ) {
        let dismiss = personalRecordDismissButton(in: app)
        let appearDeadline = Date().addingTimeInterval(appearanceTimeout)
        while Date() < appearDeadline, !dismiss.exists {
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        }
        guard dismiss.exists else { return }

        let tapDeadline = Date().addingTimeInterval(2)
        var previousFrame = CGRect.null
        while Date() < tapDeadline {
            guard dismiss.exists else { return }
            if hasOnScreenFrame(dismiss, in: app) {
                let frame = dismiss.frame
                let settled = !previousFrame.isNull
                    && abs(frame.minX - previousFrame.minX) < 1
                    && abs(frame.minY - previousFrame.minY) < 1
                    && abs(frame.width - previousFrame.width) < 1
                    && abs(frame.height - previousFrame.height) < 1
                previousFrame = frame
                if settled {
                    // Coordinate tap: `isHittable` / `tap()` fail the test when this
                    // xmark button is mid-animation even if a frame is reported.
                    dismiss.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                    break
                }
            } else {
                previousFrame = .null
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        }

        let goneDeadline = Date().addingTimeInterval(4)
        while Date() < goneDeadline, dismiss.exists, hasOnScreenFrame(dismiss, in: app) {
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        }
    }

    /// Taps the first hittable match. Elements behind a sheet stay in the tree and are skipped.
    /// Matches with a zero or off-screen frame are ignored so `isHittable` cannot fail the test.
    @MainActor
    static func tapFirstHittable(
        in app: XCUIApplication,
        matching predicate: NSPredicate,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let query = app.descendants(matching: .any).matching(predicate)
        let start = Date()
        while Date().timeIntervalSince(start) < timeout {
            for index in 0..<query.count {
                let element = query.element(boundBy: index)
                if isSafelyHittable(element, in: app) {
                    element.tap()
                    return
                }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        XCTFail("No hittable element for \(predicate)", file: file, line: line)
    }

    @MainActor
    static func tapFirstHittable(
        in app: XCUIApplication,
        identifier: String,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        tapFirstHittable(
            in: app,
            matching: NSPredicate(format: "identifier == %@", identifier),
            timeout: timeout,
            file: file,
            line: line
        )
    }

    /// First matching control by accessibility identifier, then label.
    @MainActor
    static func control(
        _ app: XCUIApplication,
        identifier: String,
        label: String
    ) -> XCUIElement {
        let buttonByID = app.buttons[identifier]
        if buttonByID.waitForExistence(timeout: 2) {
            return buttonByID
        }
        let anyByID = app.descendants(matching: .any)[identifier]
        if anyByID.waitForExistence(timeout: 1) {
            return anyByID
        }
        return app.buttons[label]
    }
}

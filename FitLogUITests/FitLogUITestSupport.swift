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
    /// Always `firstMatch` so a container identifier that leaked onto children cannot
    /// fail XCTest's unique-element snapshot (`Multiple matching elements found`).
    @MainActor
    static func identifiedElement(_ app: XCUIApplication, identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    /// Home today hero container. Prefer this over a bare identifier query.
    @MainActor
    static func todayHero(in app: XCUIApplication) -> XCUIElement {
        identifiedElement(app, identifier: "fitlog.home.todayHero")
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

    /// Wait out the personal-record banner. The overlay is a non-blocking 3.5s
    /// toast: Finish stays in the nav bar, and later steps only need the banner
    /// gone. Never query `.frame`, `.coordinate`, `.tap()`, or `.isHittable` on
    /// `fitlog.pr.dismiss` — XCTest throws if auto-dismiss removes that control
    /// between `exists` and the follow-up snapshot.
    @MainActor
    static func dismissPersonalRecordBannerIfNeeded(
        in app: XCUIApplication,
        appearanceTimeout: TimeInterval = 3
    ) {
        let dismiss = personalRecordDismissButton(in: app)
        guard dismiss.waitForExistence(timeout: appearanceTimeout) else { return }
        // 3.5s auto-dismiss + 0.25s fade + 0.3s removal, with CI slack.
        _ = dismiss.waitForNonExistence(timeout: 6)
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

    /// Starts a library workout from Home using the today hero when it matches,
    /// otherwise opens the library row and taps Start workout on the plan.
    @MainActor
    static func startLibraryWorkoutFromHome(
        _ name: String,
        in app: XCUIApplication,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let heroStart = identifiedElement(app, identifier: "fitlog.home.todayStart")
        if heroStart.waitForExistence(timeout: 4),
           heroStart.label.localizedCaseInsensitiveContains(name),
           isSafelyHittable(heroStart, in: app) {
            heroStart.tap()
            return
        }

        let row = libraryWorkout(name, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 8), "\(name) should be in the Home library", file: file, line: line)
        for _ in 0..<5 {
            if isSafelyHittable(row, in: app) { break }
            app.swipeUp()
        }
        XCTAssertTrue(isSafelyHittable(row, in: app), "\(name) library row should be hittable", file: file, line: line)
        row.tap()
        let start = planStartWorkoutButton(app)
        XCTAssertTrue(start.waitForExistence(timeout: 10), "Plan should offer Start workout for \(name)", file: file, line: line)
        start.tap()
    }

    /// First matching control by accessibility identifier, then label.
    @MainActor
    static func control(
        _ app: XCUIApplication,
        identifier: String,
        label: String
    ) -> XCUIElement {
        let buttonByID = app.buttons[identifier].firstMatch
        if buttonByID.waitForExistence(timeout: 2) {
            return buttonByID
        }
        let anyByID = identifiedElement(app, identifier: identifier)
        if anyByID.waitForExistence(timeout: 1) {
            return anyByID
        }
        return app.buttons[label].firstMatch
    }

    /// True when XCTest reports keyboard focus on this field or a descendant.
    @MainActor
    static func numericFieldHasKeyboardFocus(_ field: XCUIElement) -> Bool {
        guard field.exists else { return false }
        if let focused = field.value(forKey: "hasKeyboardFocus") as? Bool {
            return focused
        }
        if let focused = field.value(forKey: "hasKeyboardFocus") as? NSNumber {
            return focused.boolValue
        }
        return field.descendants(matching: .any)
            .matching(NSPredicate(format: "hasKeyboardFocus == 1"))
            .firstMatch
            .exists
    }

    /// Taps the field until it owns keyboard focus. Center first so padded
    /// Weight / Reps pills are hit even when the trailing chrome sits outside
    /// the inner `UITextField`.
    @MainActor
    @discardableResult
    static func focusNumericField(_ field: XCUIElement, in app: XCUIApplication) -> Bool {
        if numericFieldHasKeyboardFocus(field) {
            return true
        }
        let offsets = [
            CGVector(dx: 0.5, dy: 0.5),
            CGVector(dx: 0.35, dy: 0.5),
            CGVector(dx: 0.5, dy: 0.5)
        ]
        for offset in offsets {
            guard field.exists else { return false }
            field.coordinate(withNormalizedOffset: offset).tap()
            if waitForNumericFieldFocus(field, in: app, timeout: 2) {
                return true
            }
        }
        if isSafelyHittable(field, in: app) {
            field.tap()
        }
        return waitForNumericFieldFocus(field, in: app, timeout: 2)
    }

    @MainActor
    static func waitForNumericFieldFocus(
        _ field: XCUIElement,
        in app: XCUIApplication,
        timeout: TimeInterval
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if numericFieldHasKeyboardFocus(field) {
                return true
            }
            if keyboardFocusBelongs(to: field, in: app) {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        }
        return numericFieldHasKeyboardFocus(field) || keyboardFocusBelongs(to: field, in: app)
    }

    /// Keyboard-up fallback when `hasKeyboardFocus` is missing from the snapshot.
    /// Requires the focused text field to be this element, not a sibling pill.
    @MainActor
    private static func keyboardFocusBelongs(to field: XCUIElement, in app: XCUIApplication) -> Bool {
        guard app.keyboards.firstMatch.exists, field.exists else { return false }
        let focused = app.textFields.matching(NSPredicate(format: "hasKeyboardFocus == 1")).firstMatch
        if focused.exists {
            let placeholder = field.placeholderValue ?? ""
            let focusedPlaceholder = focused.placeholderValue ?? ""
            if !placeholder.isEmpty, placeholder == focusedPlaceholder {
                return true
            }
            return focused.label == field.label && focused.frame == field.frame
        }
        return true
    }

    /// Clears a focused numeric field. Center taps leave the caret mid-string,
    /// so Select All is preferred before sending deletes.
    @MainActor
    static func clearFocusedNumericField(_ field: XCUIElement, in app: XCUIApplication) {
        guard focusNumericField(field, in: app) else { return }
        field.press(forDuration: 0.8)
        let selectAll = app.menuItems["Select All"].firstMatch
        if selectAll.waitForExistence(timeout: 0.8) {
            selectAll.tap()
            guard waitForNumericFieldFocus(field, in: app, timeout: 1) else { return }
            field.typeText(XCUIKeyboardKey.delete.rawValue)
            return
        }
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()
        guard waitForNumericFieldFocus(field, in: app, timeout: 1) else { return }
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 16))
    }
}

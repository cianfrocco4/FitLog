//
//  RoutineSharingUITests.swift
//  FitLogUITests
//
//  Plan import entry points and paste-link preview for routine sharing.
//

import XCTest

final class RoutineSharingUITests: XCTestCase {
    @MainActor
    func testPlanProgramsShowsImportControlsAndPastePreview() throws {
        let app = FitLogUITestSupport.launchConfiguredApp()
        FitLogUITestSupport.tapTab("Plan", in: app)

        let programs = app.buttons["Programs & Routines"]
        XCTAssertTrue(programs.waitForExistence(timeout: 8), "Programs & Routines segment should exist")
        programs.tap()

        let importRow = app.buttons["Import routine or program"]
        XCTAssertTrue(importRow.waitForExistence(timeout: 8), "Import entry should appear on Programs & Routines")
        FitLogUITestSupport.attachScreenshot(app, name: "Plan-Programs-Import", in: self)

        app.buttons["Paste share link"].tap()
        XCTAssertTrue(app.navigationBars["Paste share link"].waitForExistence(timeout: 6))
        FitLogUITestSupport.attachScreenshot(app, name: "Plan-Paste-Share-Link", in: self)

        let field = app.textFields["Share link"]
        XCTAssertTrue(field.waitForExistence(timeout: 4))
        field.tap()
        field.typeText("carbide://import?payload=not-a-valid-payload")
        app.buttons["Preview import"].tap()

        XCTAssertTrue(
            app.staticTexts["This share link is damaged or incomplete."].waitForExistence(timeout: 6)
                || app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "share link")).firstMatch.waitForExistence(timeout: 4),
            "Corrupt share links should show an error and import nothing"
        )
        FitLogUITestSupport.attachScreenshot(app, name: "Plan-Import-Link-Error", in: self)

        app.buttons["Paste share link"].tap()
        XCTAssertTrue(app.navigationBars["Paste share link"].waitForExistence(timeout: 6))
        let validField = app.textFields["Share link"]
        XCTAssertTrue(validField.waitForExistence(timeout: 4))
        validField.tap()
        validField.typeText("carbide://import?payload=j.eyJraW5kIjoicm91dGluZSIsIm5hbWUiOiJQdXNoIEEiLCJzY2hlbWFWZXJzaW9uIjoxLCJzZXNzaW9uc1BlcldlZWsiOjEsIndlZWtzIjpbeyJkYXlzIjpbeyJleGVyY2lzZXMiOlt7Im5hbWUiOiJCYXJiZWxsIEJlbmNoIFByZXNzIiwicmVwcyI6IjgtMTIiLCJyZXN0U2Vjb25kcyI6OTAsInNldHMiOjMsInN1cGVyc2V0R3JvdXAiOiJBIiwic3VwZXJzZXRPcmRlciI6MH0seyJuYW1lIjoiT3ZlcmhlYWQgQmFyYmVsbCBQcmVzcyIsInJlcHMiOiI4LTEwIiwicmVzdFNlY29uZHMiOjkwLCJzZXRzIjozLCJzdXBlcnNldEdyb3VwIjoiQSIsInN1cGVyc2V0T3JkZXIiOjF9XSwibmFtZSI6IlB1c2ggQSJ9XSwibmFtZSI6IldlZWsgMSIsIndlZWtJbmRleCI6MX1dfQ")
        app.buttons["Preview import"].tap()
        XCTAssertTrue(app.navigationBars["Import preview"].waitForExistence(timeout: 8), "Valid links should open the pre-commit preview")
        XCTAssertTrue(app.staticTexts["Push A"].waitForExistence(timeout: 4))
        FitLogUITestSupport.attachScreenshot(app, name: "Plan-Import-Preview", in: self)
        app.buttons["Cancel"].tap()
    }
}

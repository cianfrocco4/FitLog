import XCTest

enum FitLogWatchUITestSupport {
    static func launch(
        extraArguments: [String] = [],
        screenshotDirectory: String? = nil
    ) -> XCUIApplication {
        let app = XCUIApplication()
        var args = [
            "-fitlog-watch-ui-testing",
            "-fitlog-watch-ui-demo",
        ]
        args.append(contentsOf: extraArguments)
        app.launchArguments = args
        if let screenshotDirectory {
            app.launchEnvironment["FITLOG_WATCH_SCREENSHOT_DIR"] = screenshotDirectory
        }
        app.launch()
        return app
    }

    static func saveScreenshot(
        _ app: XCUIApplication,
        name: String,
        directory: String,
        testCase: XCTestCase
    ) throws {
        let shot = app.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        testCase.add(attachment)

        let dirURL = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
        let path = dirURL.appendingPathComponent(name).path
        let data = shot.pngRepresentation
        try data.write(to: URL(fileURLWithPath: path))
    }

    static func assertValue(
        _ element: XCUIElement,
        contains needle: String,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), file: file, line: line)
        let haystack = [element.value as? String, element.label]
            .compactMap { $0 }
            .joined(separator: " ")
        XCTAssertTrue(
            haystack.localizedCaseInsensitiveContains(needle),
            "Expected \(element.identifier) value/label to contain \(needle); got value=\(String(describing: element.value)) label=\(element.label)",
            file: file,
            line: line
        )
    }
}
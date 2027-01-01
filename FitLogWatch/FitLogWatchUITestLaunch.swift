import Foundation

/// UI-test-only launch flags for the Watch app. Ignored unless `-fitlog-watch-ui-demo` is set
/// (XCTest configuration alone does not enable demo fixtures).
enum FitLogWatchUITestLaunch {
    enum ScreenshotPhase: String {
        case currentSet = "current-set"
        case rest = "rest"
        case confirmation = "confirmation"
        case zeroReps = "zero-reps"
        case cardio = "cardio"
        case rejection = "rejection"
    }

    static var isUITestingProcess: Bool {
        ProcessInfo.processInfo.arguments.contains("-fitlog-watch-ui-testing")
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    static var usesDemoSnapshot: Bool {
        isUITestingProcess && ProcessInfo.processInfo.arguments.contains("-fitlog-watch-ui-demo")
    }

    static var screenshotPhase: ScreenshotPhase? {
        guard usesDemoSnapshot else { return nil }
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: "-fitlog-watch-ui-screenshot-phase"), idx + 1 < args.count else {
            return nil
        }
        return ScreenshotPhase(rawValue: args[idx + 1])
    }

    static var freezesLogConfirmation: Bool {
        screenshotPhase == .confirmation
    }

    static var screenshotExportDirectory: String? {
        ProcessInfo.processInfo.environment["FITLOG_WATCH_SCREENSHOT_DIR"]
    }

    static var isExportingAppStoreScreenshots: Bool {
        isUITestingProcess
            && ProcessInfo.processInfo.arguments.contains("-fitlog-watch-ui-export-screenshots")
    }

    static var shouldWriteScreenshotsToDisk: Bool {
        isExportingAppStoreScreenshots && screenshotExportDirectory != nil
    }
}
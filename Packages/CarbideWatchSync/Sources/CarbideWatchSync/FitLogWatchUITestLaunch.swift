import Foundation

/// UI-test-only launch flags for the Watch app. Ignored unless `-fitlog-watch-ui-demo` is set
/// (XCTest configuration alone does not enable demo fixtures).
public enum FitLogWatchUITestLaunch {
    public enum ScreenshotPhase: String {
        case currentSet = "current-set"
        case rest = "rest"
        case restSkip = "rest-skip"
        case restRejection = "rest-rejection"
        case confirmation = "confirmation"
        case zeroReps = "zero-reps"
        case cardio = "cardio"
        case rejection = "rejection"
        case offlineQueued = "offline-queued"
    }

    public static var isUITestingProcess: Bool {
        ProcessInfo.processInfo.arguments.contains("-fitlog-watch-ui-testing")
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    public static var usesDemoSnapshot: Bool {
        isUITestingProcess && ProcessInfo.processInfo.arguments.contains("-fitlog-watch-ui-demo")
    }

    public static var screenshotPhase: ScreenshotPhase? {
        guard usesDemoSnapshot else { return nil }
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: "-fitlog-watch-ui-screenshot-phase"), idx + 1 < args.count else {
            return nil
        }
        return ScreenshotPhase(rawValue: args[idx + 1])
    }

    public static var freezesLogConfirmation: Bool {
        // Demo UI tests assert the confirmation screen; keep it up so the
        // 1.5s live dismiss cannot race XCTest's first existence poll.
        usesDemoSnapshot
    }

    public static var simulatesOfflineLog: Bool {
        screenshotPhase == .offlineQueued
    }

    public static var simulatesImmediateLogAck: Bool {
        usesDemoSnapshot && !simulatesOfflineLog
    }

    public static var screenshotExportDirectory: String? {
        ProcessInfo.processInfo.environment["FITLOG_WATCH_SCREENSHOT_DIR"]
    }

    public static var isExportingAppStoreScreenshots: Bool {
        isUITestingProcess
            && ProcessInfo.processInfo.arguments.contains("-fitlog-watch-ui-export-screenshots")
    }

    public static var shouldWriteScreenshotsToDisk: Bool {
        isExportingAppStoreScreenshots && screenshotExportDirectory != nil
    }
}

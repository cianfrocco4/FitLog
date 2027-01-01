//
//  FitLogUITestLaunch.swift
//  FitLog
//
//  When automated tests run (`-fitlog-ui-testing`, `FITLOG_UI_TESTING=1`, hosted unit tests,
//  or CI), the app skips flows that commonly stall or flake on Xcode Cloud (Sign in with Apple
//  credential refresh, notification permission prompts, etc.). Does not affect normal installs.
//
//  Premium unlock / fake login for UI tests are DEBUG-only (see EntitlementStore, AuthViewModel).
//  Optional `-fitlog-ui-persona` seeds a snapshot user after `-fitlog-ui-reset-store`.
//  Daily living: `-fitlog-ui-daily-living -fitlog-ui-persistent-store -fitlog-ui-persona <id>`
//  (does not reset; each persona has its own FitLogData-sim-*.store).
//  Reviews: `-fitlog-ui-write-review` writes likes/dislikes/bugs to Documents JSONL.
//  In-app review probe: `-fitlog-ui-surface-review` shows a test marker instead of StoreKit.
//  Optional `-fitlog-ui-readiness-score <1-100>` seeds today's readiness snapshot.
//  Screenshot capture uses the same flag to paint a populated Home readiness gauge
//  when Simulator HealthKit has no samples.
//  Carbide App Store screenshots: `-fitlog-ui-carbide-screenshots` seeds a 1-turn
//  Coach conversation. Ignored unless UI testing is on.
//

import Foundation

enum FitLogUITestLaunch {
    static var isActive: Bool {
        ProcessInfo.processInfo.arguments.contains("-fitlog-ui-testing")
            || ProcessInfo.processInfo.environment["FITLOG_UI_TESTING"] == "1"
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || ProcessInfo.processInfo.environment["CI"] == "true"
            || ProcessInfo.processInfo.environment["XCODE_CLOUD"] == "1"
    }

    /// UI tests that exercise onboarding omit `-fitlog-skip-onboarding`.
    static var shouldSkipOnboarding: Bool {
        ProcessInfo.processInfo.arguments.contains("-fitlog-skip-onboarding")
            || ProcessInfo.processInfo.environment["FITLOG_SKIP_ONBOARDING"] == "1"
    }

    /// Clears first-run flags so onboarding is shown even if a previous UI test completed it.
    static var shouldForceOnboarding: Bool {
        ProcessInfo.processInfo.arguments.contains("-fitlog-force-onboarding")
    }

    /// Wipe local workouts/history on launch so each XCUITest starts from a known store.
    static var shouldResetStore: Bool {
        ProcessInfo.processInfo.arguments.contains("-fitlog-ui-reset-store")
            || ProcessInfo.processInfo.environment["FITLOG_UI_RESET_STORE"] == "1"
    }

    /// UI-test store reset starts with an empty `CarbideSnapshots/` directory.
    /// Erase-all keeps recovery snapshots; this reset path must not.
    @MainActor
    static func purgeLocalSnapshotsForStoreReset(_ dataTransfer: DataTransferServiceClient) {
        dataTransfer.purgeLocalSnapshots()
    }

    /// Keep per-persona SwiftData files so daily living runs accumulate History.
    static var usesPersistentPersonaStore: Bool {
        ProcessInfo.processInfo.arguments.contains("-fitlog-ui-persistent-store")
            || ProcessInfo.processInfo.environment["FITLOG_UI_PERSISTENT_STORE"] == "1"
            || isDailyLiving
    }

    /// One calendar tick: bootstrap if needed, then log today when it is a training day.
    static var isDailyLiving: Bool {
        ProcessInfo.processInfo.arguments.contains("-fitlog-ui-daily-living")
            || ProcessInfo.processInfo.environment["FITLOG_UI_DAILY_LIVING"] == "1"
    }

    /// After launch (and after a living tick when that flag is set), write a likes/dislikes/bugs report.
    static var shouldWriteReview: Bool {
        ProcessInfo.processInfo.arguments.contains("-fitlog-ui-write-review")
            || ProcessInfo.processInfo.environment["FITLOG_UI_WRITE_REVIEW"] == "1"
    }

    /// UI tests only. Replaces the system review dialog with an in-app marker the test can see.
    /// Production launches never set this, and StoreKit is still skipped for every other UI test.
    static var shouldSurfaceReviewPrompt: Bool {
        isActive && (
            ProcessInfo.processInfo.arguments.contains("-fitlog-ui-surface-review")
            || ProcessInfo.processInfo.environment["FITLOG_UI_SURFACE_REVIEW"] == "1"
        )
    }

    /// True only when this process was launched as a UI test (`-fitlog-ui-testing` / `FITLOG_UI_TESTING`).
    /// Narrower than `isActive`, which is also true for hosted unit tests and CI.
    static var isUITestingProcess: Bool {
        ProcessInfo.processInfo.arguments.contains("-fitlog-ui-testing")
            || ProcessInfo.processInfo.environment["FITLOG_UI_TESTING"] == "1"
    }

    /// Populated readiness score for Simulator screenshot capture and share-card UI tests.
    /// Ignored unless UI testing is on.
    static var uiTestingReadinessScoreOverride: Int? {
        guard isUITestingProcess else { return nil }
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "-fitlog-ui-readiness-score"), idx + 1 < args.count,
           let value = Int(args[idx + 1]), (1...100).contains(value) {
            return value
        }
        if let env = ProcessInfo.processInfo.environment["FITLOG_UI_READINESS_SCORE"],
           let value = Int(env), (1...100).contains(value) {
            return value
        }
        return nil
    }

    /// Share-card tests read the same UI-test readiness override.
    static var readinessScore: Int? { uiTestingReadinessScoreOverride }

    /// Carbide App Store screenshot capture. Seeds Coach copy plus a populated
    /// Home program / progress fixture. Ignored unless this process was launched as a UI test.
    static var isCarbideScreenshotCapture: Bool {
        isUITestingProcess && (
            ProcessInfo.processInfo.arguments.contains("-fitlog-ui-carbide-screenshots")
            || ProcessInfo.processInfo.environment["FITLOG_UI_CARBIDE_SCREENSHOTS"] == "1"
        )
    }

    /// Paired iPhone + Watch offline proof: seeds Push A bench history at 185 lb and starts the workout.
    static var isWatchWorkoutDemo: Bool {
        isUITestingProcess && ProcessInfo.processInfo.arguments.contains("-fitlog-watch-workout-demo")
    }

    /// Screenshot-only Coach thread. Other UI tests keep an empty Coach chat.
    static var shouldSeedCarbideScreenshotCoach: Bool { isCarbideScreenshotCapture }

    static let reviewProbeReasonKey = "reason"

    static var persona: FitLogSimulatedUserPersona? {
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "-fitlog-ui-persona"), idx + 1 < args.count {
            return FitLogSimulatedUserPersona(rawValue: args[idx + 1])
        }
        if let env = ProcessInfo.processInfo.environment["FITLOG_UI_PERSONA"], !env.isEmpty {
            return FitLogSimulatedUserPersona(rawValue: env)
        }
        return nil
    }

    /// SwiftData filename. Living users isolate stores so five personas can share one Simulator.
    static var modelStoreFileName: String {
        if usesPersistentPersonaStore, let persona {
            return persona.persistentStoreFileName
        }
        return "FitLogData.store"
    }
}

extension Notification.Name {
    /// Posted when the UI-test review probe records a prompt StoreKit would have shown.
    static let fitlogUITestReviewPrompted = Notification.Name("fitlog.uitest.reviewPrompted")
}

/// Survives completion-view recreation when the share preview dismisses.
@MainActor
enum FitLogUITestReviewProbe {
    static var lastReason: String?
}

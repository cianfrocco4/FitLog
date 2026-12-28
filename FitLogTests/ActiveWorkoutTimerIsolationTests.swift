//
//  ActiveWorkoutTimerIsolationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct ActiveWorkoutTimerIsolationTests {
    @Test func elapsedAndRestFormatting_useStableReferenceDates() {
        let start = Date(timeIntervalSince1970: 1_000)
        let now = Date(timeIntervalSince1970: 1_090)
        let pausedAt = Date(timeIntervalSince1970: 1_060)

        #expect(
            ActiveWorkoutTimerIsolation.elapsedSeconds(
                now: now,
                startTime: start,
                totalPausedDuration: 10,
                pausedAt: nil
            ) == 80
        )
        #expect(
            ActiveWorkoutTimerIsolation.elapsedSeconds(
                now: now,
                startTime: start,
                totalPausedDuration: 10,
                pausedAt: pausedAt
            ) == 50
        )
        #expect(ActiveWorkoutTimerIsolation.formatElapsed(seconds: 80) == "1:20")
        #expect(ActiveWorkoutTimerIsolation.formatElapsed(seconds: 3_661) == "1:01:01")

        let endsAt = Date(timeIntervalSince1970: 1_120)
        #expect(ActiveWorkoutTimerIsolation.remainingRestSeconds(now: now, endsAt: endsAt) == 30)
        #expect(ActiveWorkoutTimerIsolation.remainingRestSeconds(now: endsAt, endsAt: endsAt) == 0)
        #expect(ActiveWorkoutTimerIsolation.restPillText(remainingSeconds: 45) == "Rest 45s")
        #expect(ActiveWorkoutTimerIsolation.restPillText(remainingSeconds: 0) == nil)
        #expect(ActiveWorkoutTimerIsolation.tickInterval == 1)
    }

    @Test func pullUpSheet_doesNotObserveOneSecondTickCounters() throws {
        guard let sheet = try sourceFile("FitLog/CurrentWorkoutPullUpSheet.swift") else { return }
        guard let header = try sourceFile("FitLog/Features/ActiveWorkout/Views/ActiveWorkoutMergedHeader.swift") else { return }
        guard let leaves = try sourceFile("FitLog/Features/ActiveWorkout/Views/IsolatedWorkoutTimerViews.swift") else { return }

        #expect(!sheet.contains("workoutElapsedFormatted"))
        #expect(!sheet.contains("currentVM.remainingRestTime"))
        #expect(!sheet.contains("clock.elapsedSeconds"))
        #expect(!sheet.contains("Timer.publish"))
        #expect(sheet.contains("ActiveWorkoutElapsedTimerSnapshot"))
        #expect(sheet.contains("ActiveWorkoutRestTimerSnapshot"))
        #expect(sheet.contains("isRestCountdownActive"))
        #expect(header.contains("IsolatedElapsedTimerText"))
        #expect(header.contains("IsolatedRestTimerPill"))
        #expect(leaves.contains("TimelineView(.periodic(from: .now, by: ActiveWorkoutTimerIsolation.tickInterval))"))
        #expect(header.contains("fitlog.workout.skipRest") || header.contains("activeWorkoutSkipRest"))
    }

    private func sourceFile(_ relativePath: String) throws -> String? {
        let testsDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let root = testsDir.deletingLastPathComponent()
        let url = root.appending(path: relativePath)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try String(contentsOf: url, encoding: .utf8)
    }
}

//
//  HistoryShareSummaryAvailabilityTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct HistoryShareSummaryAvailabilityTests {
    @Test func completedWorkingSession_canShare() {
        let session = makeSession(endTime: Date(), sets: [
            LoggedSet(id: UUID(), weight: 135, reps: 8, restTime: 90, timestamp: Date(), setType: .working)
        ])
        #expect(HistoryShareSummaryAvailability.canShare(session))
        #expect(HistoryShareSummaryAvailability.publishedSetCount(session) == 1)
    }

    @Test func inProgressSession_cannotShare() {
        let session = makeSession(endTime: nil, sets: [
            LoggedSet(id: UUID(), weight: 135, reps: 8, restTime: 90, timestamp: Date(), setType: .working)
        ])
        #expect(!HistoryShareSummaryAvailability.canShare(session))
    }

    @Test func warmupOnlySession_cannotShare() {
        let session = makeSession(endTime: Date(), sets: [
            LoggedSet(id: UUID(), weight: 95, reps: 8, restTime: 60, timestamp: Date(), setType: .warmup)
        ])
        #expect(!HistoryShareSummaryAvailability.canShare(session))
        #expect(HistoryShareSummaryAvailability.publishedSetCount(session) == 0)
    }

    @Test func emptyCompletedSession_cannotShare() {
        let session = makeSession(endTime: Date(), sets: [])
        #expect(!HistoryShareSummaryAvailability.canShare(session))
        #expect(HistoryShareSummaryAvailability.publishedSetCount(session) == 0)
    }

    @Test func timedHoldSession_canShare() {
        let session = makeSession(endTime: Date(), sets: [
            LoggedSet(id: UUID(), weight: 0, reps: 45, restTime: 0, timestamp: Date(), setType: .timed)
        ])
        #expect(HistoryShareSummaryAvailability.canShare(session))
        #expect(HistoryShareSummaryAvailability.publishedSetCount(session) == 1)
    }

    @Test func cardioOnlySession_canShare() {
        let session = makeSession(endTime: Date(), sets: [
            LoggedSet(
                id: UUID(),
                weight: 0,
                reps: 0,
                restTime: 0,
                timestamp: Date(),
                setType: .working,
                cardioMetrics: CardioMetrics(durationSec: 2700, distanceM: 5000)
            )
        ])
        #expect(HistoryShareSummaryAvailability.canShare(session))
        #expect(HistoryShareSummaryAvailability.publishedSetCount(session) == 1)
    }

    @Test func sessionDetailView_wiresStoryShareSheet() throws {
        let testsDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let root = testsDir.deletingLastPathComponent()
        let url = root.appending(path: "FitLog/Features/History/Views/SessionDetailView.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        #expect(source.contains("HistoryShareSummaryAvailability.canShare"))
        #expect(source.contains("WorkoutSummaryStoryPreviewSheet"))
        #expect(source.contains("FitLogA11yID.historyShareSummary"))
        #expect(source.contains("Share summary"))
        #expect(!source.contains("WorkoutSharePreviewSheet("))
    }

    private func makeSession(endTime: Date?, sets: [LoggedSet]) -> WorkoutSession {
        let exercise = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: "Bench Press")),
            recommendedSets: 1,
            recommendedReps: "8"
        )
        return WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push A", exercises: [exercise]),
            startTime: Date().addingTimeInterval(-3600),
            endTime: endTime,
            exerciseLogs: [
                ExerciseLog(id: UUID(), workoutExercise: exercise, loggedSets: sets)
            ]
        )
    }
}

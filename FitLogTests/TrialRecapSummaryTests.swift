//
//  TrialRecapSummaryTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct TrialRecapSummaryTests {

    @Test func build_aggregatesWorkoutsSetsVolumePRsAndTopLifts() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let end = start.addingTimeInterval(14 * 24 * 3_600)
        let summary = TrialRecapSummary.build(
            workouts: [
                TrialRecapWorkoutSnapshot(
                    completedAt: start.addingTimeInterval(3_600),
                    sets: [
                        TrialRecapSetSnapshot(countsTowardVolume: true, volumeLoad: 1_000),
                        TrialRecapSetSnapshot(countsTowardVolume: false, volumeLoad: 0),
                        TrialRecapSetSnapshot(countsTowardVolume: true, volumeLoad: 800)
                    ],
                    topLifts: [
                        TrialRecapLiftSnapshot(exerciseName: "Bench Press", weightLb: 185, reps: 5),
                        TrialRecapLiftSnapshot(exerciseName: "Squat", weightLb: 225, reps: 5)
                    ]
                ),
                TrialRecapWorkoutSnapshot(
                    completedAt: start.addingTimeInterval(2 * 24 * 3_600),
                    sets: [
                        TrialRecapSetSnapshot(countsTowardVolume: true, volumeLoad: 1_200)
                    ],
                    topLifts: [
                        TrialRecapLiftSnapshot(exerciseName: "Bench Press", weightLb: 195, reps: 3)
                    ]
                )
            ],
            personalRecords: [
                TrialRecapPRSnapshot(
                    exerciseName: "Bench Press",
                    kind: "Heaviest load",
                    value: 195,
                    achievedAt: start.addingTimeInterval(2 * 24 * 3_600)
                )
            ],
            trialStartedAt: start,
            trialExpiresAt: end
        )

        #expect(summary.workoutsLogged == 2)
        #expect(summary.setsLogged == 3)
        #expect(summary.totalVolumeLbRep == 3_000)
        #expect(summary.personalRecordCount == 1)
        #expect(summary.topLifts.map { $0.exerciseName } == ["Squat", "Bench Press"])
        #expect(summary.topLifts.first?.weightLb == 225)
        #expect(summary.hasTrainingProgress)
    }

    @Test func build_ignoresWorkOutsideTheTrialWindow() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let end = start.addingTimeInterval(14 * 24 * 3_600)
        let summary = TrialRecapSummary.build(
            workouts: [
                TrialRecapWorkoutSnapshot(
                    completedAt: start.addingTimeInterval(-60),
                    sets: [TrialRecapSetSnapshot(countsTowardVolume: true, volumeLoad: 500)],
                    topLifts: [TrialRecapLiftSnapshot(exerciseName: "Deadlift", weightLb: 315, reps: 1)]
                ),
                TrialRecapWorkoutSnapshot(
                    completedAt: end.addingTimeInterval(60),
                    sets: [TrialRecapSetSnapshot(countsTowardVolume: true, volumeLoad: 500)],
                    topLifts: []
                )
            ],
            personalRecords: [
                TrialRecapPRSnapshot(
                    exerciseName: "Deadlift",
                    kind: "Heaviest load",
                    value: 315,
                    achievedAt: start.addingTimeInterval(-10)
                )
            ],
            trialStartedAt: start,
            trialExpiresAt: end
        )
        #expect(summary.workoutsLogged == 0)
        #expect(summary.setsLogged == 0)
        #expect(summary.totalVolumeLbRep == 0)
        #expect(summary.personalRecordCount == 0)
        #expect(summary.topLifts.isEmpty)
        #expect(!summary.hasTrainingProgress)
    }

    @Test func workoutSnapshots_skipIncompleteSessionsAndWarmups() {
        let exercise = Exercise(
            id: UUID(),
            name: "Bench Press",
            description: "",
            targetedMuscles: [.chest]
        )
        let workoutExercise = WorkoutExercise(id: UUID(), exercise: exercise)
        let completedAt = Date(timeIntervalSince1970: 1_800_050_000)
        let completed = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push", exercises: [workoutExercise]),
            startTime: completedAt.addingTimeInterval(-1_800),
            endTime: completedAt,
            exerciseLogs: [
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: workoutExercise,
                    loggedSets: [
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 8,
                            restTime: 90,
                            timestamp: completedAt,
                            setType: .warmup
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 5,
                            restTime: 90,
                            timestamp: completedAt,
                            setType: .working
                        )
                    ]
                )
            ]
        )
        let incomplete = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push", exercises: [workoutExercise]),
            startTime: completedAt,
            endTime: nil,
            exerciseLogs: []
        )

        let snapshots = TrialRecapSummary.workoutSnapshots(from: [completed, incomplete])
        #expect(snapshots.count == 1)
        #expect(snapshots[0].sets.filter { $0.countsTowardVolume }.count == 1)
        #expect(snapshots[0].topLifts.map { $0.exerciseName } == ["Bench Press"])
        #expect(snapshots[0].topLifts.first?.weightLb == 185)
    }
}

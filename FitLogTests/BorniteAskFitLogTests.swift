//
//  BorniteAskFitLogTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct BorniteAskFitLogTests {

    @Test func lastFailureRestIgnoresWarmupWorkingDropSetAndSkipsCardio() {
        let benchId = UUID()
        let inclineId = UUID()
        let zone2Id = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 600,
            activeExerciseIds: [inclineId],
            exercises: [
                (
                    "Bench Press",
                    benchId,
                    3,
                    "8",
                    90,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 95,
                            reps: 8,
                            restTime: 40,
                            timestamp: Date().addingTimeInterval(-90),
                            setType: .warmup
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 150,
                            timestamp: Date().addingTimeInterval(-30),
                            setType: .working
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 165,
                            reps: 8,
                            restTime: 110,
                            timestamp: Date().addingTimeInterval(-25),
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 135, reps: 6)]
                        )
                    ]
                ),
                (
                    "Incline Press",
                    inclineId,
                    4,
                    "10",
                    120,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 95,
                            reps: 10,
                            restTime: 75,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .failure
                        )
                    ]
                ),
                (
                    "Zone 2",
                    zone2Id,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .steadyState, targetDurationSec: 45 * 60),
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 0,
                            reps: 0,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .failure,
                            cardioMetrics: CardioMetrics(durationSec: 45 * 60)
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = BorniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Push A")
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.lastFailureRestSeconds == 75)
        #expect(snapshot.lastFailureRestExerciseName == "Incline Press")
        #expect(snapshot.failureSetsLogged == 1)
        #expect(snapshot.canUseLastFailureRest)
        #expect(BorniteAskFitLog.lastFailureRestTargetSeconds(snapshot: snapshot) == 75)
        #expect(
            BorniteAskFitLog.useThisWorkoutLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute, 15 seconds."
        )
        #expect(
            BorniteAskFitLog.thisWorkoutLastFailureRestDialog(snapshot: snapshot)
                == "Last failure rest this workout was 1 minute, 15 seconds on Incline Press."
        )
        #expect(
            BorniteAskFitLog.thisWorkoutFailureSetsLoggedDialog(snapshot: snapshot)
                == "1 failure set logged this workout."
        )
    }

    @Test func workingOnlyDoesNotBorrowWorkingRestAsFailure() {
        let benchId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [benchId],
            exercises: [
                (
                    "Bench Press",
                    benchId,
                    3,
                    "8",
                    90,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 120,
                            timestamp: Date(),
                            setType: .working
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = BorniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastFailureRestSeconds == nil)
        #expect(snapshot.failureSetsLogged == 0)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            BorniteAskFitLog.useThisWorkoutLastFailureRestDialog(snapshot: snapshot, now: now)
                == BorniteAskFitLog.noFailureRestDialog
        )
        #expect(
            BorniteAskFitLog.thisWorkoutLastFailureRestDialog(snapshot: snapshot)
                == BorniteAskFitLog.noFailureRestDialog
        )
        #expect(
            BorniteAskFitLog.thisWorkoutFailureSetsLoggedDialog(snapshot: snapshot)
                == BorniteAskFitLog.noFailureSetsDialog
        )
    }

    @Test func warmupOnlyDoesNotBorrowWarmupRestAsFailure() {
        let benchId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [benchId],
            exercises: [
                (
                    "Bench Press",
                    benchId,
                    3,
                    "8",
                    90,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 95,
                            reps: 8,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .warmup
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = BorniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastFailureRestSeconds == nil)
        #expect(snapshot.failureSetsLogged == 0)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            BorniteAskFitLog.thisWorkoutLastFailureRestDialog(snapshot: snapshot)
                == BorniteAskFitLog.noFailureRestDialog
        )
    }

    @Test func dropSetAndDropSegmentsDoNotCountAsFailure() {
        let benchId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [benchId],
            exercises: [
                (
                    "Bench Press",
                    benchId,
                    3,
                    "8",
                    90,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 6,
                            restTime: 80,
                            timestamp: Date(),
                            setType: .working,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 155,
                            reps: 8,
                            restTime: 70,
                            timestamp: Date().addingTimeInterval(-5),
                            setType: .dropSet
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = BorniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastFailureRestSeconds == nil)
        #expect(snapshot.failureSetsLogged == 0)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            BorniteAskFitLog.thisWorkoutLastFailureRestDialog(snapshot: snapshot)
                == BorniteAskFitLog.noFailureRestDialog
        )
    }

    @Test func amrapTimedAndIntervalRestDoNotCountAsFailure() {
        let benchId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [benchId],
            exercises: [
                (
                    "Bench Press",
                    benchId,
                    3,
                    "8",
                    90,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 20,
                            restTime: 95,
                            timestamp: Date().addingTimeInterval(-30),
                            setType: .amrap
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 95,
                            reps: 0,
                            restTime: 85,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .timed
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 0,
                            reps: 0,
                            restTime: 45,
                            timestamp: Date(),
                            setType: .intervalRest
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = BorniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastFailureRestSeconds == nil)
        #expect(snapshot.failureSetsLogged == 0)
        #expect(snapshot.canUseLastFailureRest == false)
    }

    @Test func laterFailureRestBeatsEarlierOnAnyRow() {
        let benchId = UUID()
        let inclineId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [benchId],
            exercises: [
                (
                    "Bench Press",
                    benchId,
                    4,
                    "8",
                    90,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 40,
                            timestamp: Date().addingTimeInterval(-30),
                            setType: .failure
                        )
                    ]
                ),
                (
                    "Incline Press",
                    inclineId,
                    4,
                    "10",
                    150,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 10,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .failure
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = BorniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastFailureRestSeconds == 90)
        #expect(snapshot.lastFailureRestExerciseName == "Incline Press")
        #expect(snapshot.failureSetsLogged == 2)
        #expect(
            BorniteAskFitLog.thisWorkoutLastFailureRestDialog(snapshot: snapshot)
                == "Last failure rest this workout was 1 minute, 30 seconds on Incline Press."
        )
        #expect(
            BorniteAskFitLog.useThisWorkoutLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute, 30 seconds."
        )
        #expect(
            BorniteAskFitLog.thisWorkoutFailureSetsLoggedDialog(snapshot: snapshot)
                == "2 failure sets logged this workout."
        )
    }

    @Test func idleAndExpiredRestDoNotInventAStart() {
        let benchId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [benchId],
            exercises: [
                (
                    "Bench Press",
                    benchId,
                    3,
                    "8",
                    90,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .failure
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let idle = BorniteAskFitLog.querySnapshot(inProgress: live, restEndsAt: nil, now: now)
        #expect(idle.canUseLastFailureRest == false)
        #expect(
            BorniteAskFitLog.useThisWorkoutLastFailureRestDialog(snapshot: idle, now: now)
                == BorniteAskFitLog.noRestTimerDialog
        )
        #expect(
            BorniteAskFitLog.thisWorkoutLastFailureRestDialog(snapshot: idle)
                == "Last failure rest this workout was 1 minute, 30 seconds on Bench Press."
        )
        #expect(
            BorniteAskFitLog.thisWorkoutFailureSetsLoggedDialog(snapshot: idle)
                == "1 failure set logged this workout."
        )

        let expired = BorniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(-5),
            now: now
        )
        #expect(expired.canUseLastFailureRest == false)
        #expect(
            BorniteAskFitLog.useThisWorkoutLastFailureRestDialog(snapshot: expired, now: now)
                == BorniteAskFitLog.noRestTimerDialog
        )
    }

    @Test func remainingOneSecondCanUseLastFailureRestWithoutStartingRest() {
        let benchId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [benchId],
            exercises: [
                (
                    "Bench Press",
                    benchId,
                    3,
                    "8",
                    90,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 210,
                            timestamp: Date(),
                            setType: .failure
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = BorniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(1),
            now: now
        )
        #expect(snapshot.canUseLastFailureRest)
        #expect(BorniteAskFitLog.lastFailureRestTargetSeconds(snapshot: snapshot) == 210)
        #expect(
            BorniteAskFitLog.useThisWorkoutLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Rest now 3 minutes, 30 seconds."
        )
    }

    @Test func failureRestAboveCapStopsAtTenMinutesAndDoesNotSkip() {
        let benchId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [benchId],
            exercises: [
                (
                    "Bench Press",
                    benchId,
                    3,
                    "8",
                    90,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 900,
                            timestamp: Date(),
                            setType: .failure
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = BorniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastFailureRestSeconds == 900)
        #expect(BorniteAskFitLog.lastFailureRestTargetSeconds(snapshot: snapshot) == 600)
        #expect(
            BorniteAskFitLog.useThisWorkoutLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Rest now 10 minutes."
        )
        #expect(snapshot.canUseLastFailureRest)
    }

    @Test func zeroFailureRestSkipsThatSetForRestButStillCountsTheSet() {
        let benchId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [benchId],
            exercises: [
                (
                    "Bench Press",
                    benchId,
                    3,
                    "8",
                    90,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 60,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .failure
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 155,
                            reps: 8,
                            restTime: 0,
                            timestamp: Date(),
                            setType: .failure
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = BorniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastFailureRestSeconds == 60)
        #expect(snapshot.failureSetsLogged == 2)
        #expect(BorniteAskFitLog.lastFailureRestTargetSeconds(snapshot: snapshot) == 60)
        #expect(
            BorniteAskFitLog.useThisWorkoutLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute."
        )
        #expect(
            BorniteAskFitLog.thisWorkoutFailureSetsLoggedDialog(snapshot: snapshot)
                == "2 failure sets logged this workout."
        )
    }

    @Test func finishedAndMissingSessionsStayQuiet() {
        let benchId = UUID()
        let finished = session(
            name: "Push A",
            endedAt: Date(),
            duration: 600,
            activeExerciseIds: [benchId],
            exercises: [
                (
                    "Bench Press",
                    benchId,
                    3,
                    "8",
                    90,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 75,
                            timestamp: Date(),
                            setType: .failure
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let finishedSnapshot = BorniteAskFitLog.querySnapshot(
            inProgress: finished,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(finishedSnapshot.inProgressWorkoutName == nil)
        #expect(finishedSnapshot.canUseLastFailureRest == false)
        #expect(
            BorniteAskFitLog.useThisWorkoutLastFailureRestDialog(snapshot: finishedSnapshot, now: now)
                == BorniteAskFitLog.noInProgressDialog
        )
        #expect(
            BorniteAskFitLog.thisWorkoutLastFailureRestDialog(snapshot: finishedSnapshot)
                == BorniteAskFitLog.noInProgressDialog
        )
        #expect(
            BorniteAskFitLog.thisWorkoutFailureSetsLoggedDialog(snapshot: finishedSnapshot)
                == BorniteAskFitLog.noInProgressDialog
        )

        let missing = BorniteAskFitLog.querySnapshot(inProgress: nil, restEndsAt: nil)
        #expect(
            BorniteAskFitLog.thisWorkoutFailureSetsLoggedDialog(snapshot: missing)
                == BorniteAskFitLog.noInProgressDialog
        )
    }

    @Test func openPlaceholderDoesNotInventFailureRestFromTheSlot() {
        let benchId = UUID()
        let flyId = UUID()
        let openSlot = WorkoutExercise(
            id: UUID(),
            resolution: .flexible(
                SlotBlueprint(
                    id: UUID(),
                    label: "Pick later",
                    targetedMuscles: [.chest],
                    defaultExerciseId: nil
                )
            ),
            recommendedSets: 3,
            recommendedReps: "8"
        )
        let bench = workoutExercise("Bench Press", benchId, 3, "8", 90, nil)
        let fly = workoutExercise("Chest Fly", flyId, 3, "12", 60, nil)
        let live = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push A", exercises: [bench, openSlot, fly]),
            startTime: Date().addingTimeInterval(-200),
            exerciseLogs: [
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: bench,
                    loggedSets: [
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 75,
                            timestamp: Date(),
                            setType: .working
                        )
                    ]
                ),
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: openSlot,
                    loggedSets: [
                        LoggedSet(
                            id: UUID(),
                            weight: 0,
                            reps: 8,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .failure
                        )
                    ]
                ),
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: fly,
                    loggedSets: []
                )
            ],
            activeExerciseIds: [benchId]
        )
        let now = Date()
        let snapshot = BorniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.lastFailureRestSeconds == nil)
        #expect(snapshot.failureSetsLogged == 0)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            BorniteAskFitLog.thisWorkoutLastFailureRestDialog(snapshot: snapshot)
                == "Push A still has an open slot."
        )
        #expect(
            BorniteAskFitLog.useThisWorkoutLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Push A still has an open slot."
        )
        #expect(
            BorniteAskFitLog.thisWorkoutFailureSetsLoggedDialog(snapshot: snapshot)
                == "Push A still has an open slot."
        )
    }

    @Test func failureRestStillAppliesWhenLaterRowsAreIncomplete() {
        let benchId = UUID()
        let inclineId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [benchId],
            completedExerciseIds: [],
            exercises: [
                (
                    "Bench Press",
                    benchId,
                    3,
                    "8",
                    90,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 95,
                            reps: 8,
                            restTime: 45,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .warmup
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 75,
                            timestamp: Date(),
                            setType: .failure
                        )
                    ]
                ),
                (
                    "Incline Press",
                    inclineId,
                    4,
                    "10",
                    90,
                    nil,
                    []
                )
            ]
        )
        let now = Date()
        let snapshot = BorniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.isReadyToFinish == false)
        #expect(snapshot.canUseLastFailureRest)
        #expect(snapshot.failureSetsLogged == 1)
        #expect(
            BorniteAskFitLog.thisWorkoutFailureSetsLoggedDialog(snapshot: snapshot)
                == "1 failure set logged this workout."
        )
        #expect(
            BorniteAskFitLog.useThisWorkoutLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute, 15 seconds."
        )
    }

    @Test func noFocusDoesNotBlockThisWorkoutFailureRest() {
        let benchId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [],
            exercises: [
                (
                    "Bench Press",
                    benchId,
                    3,
                    "8",
                    90,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 50,
                            timestamp: Date(),
                            setType: .failure
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = BorniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == nil)
        #expect(snapshot.canUseLastFailureRest)
        #expect(snapshot.lastFailureRestSeconds == 50)
        #expect(
            BorniteAskFitLog.useThisWorkoutLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Rest now 50 seconds."
        )
    }

    @Test func borniteSessionSnapshotRoundTripsThroughIntentBridge() {
        let original = FitLogIntentBridge.BorniteSessionSnapshot(
            inProgressWorkoutName: "Push A",
            focusedExerciseName: "Bench Press",
            focusedIsIncomplete: true,
            lastFailureRestSeconds: 40,
            lastFailureRestExerciseName: "Bench Press",
            failureSetsLogged: 2,
            canUseLastFailureRest: true,
            restEndsAtEpoch: 1_700_000_090,
            hasOpenPlaceholder: false,
            isReadyToFinish: false
        )
        FitLogIntentBridge.publishBorniteSessionSnapshot(original)
        let loaded = FitLogIntentBridge.loadBorniteSessionSnapshot()
        #expect(loaded == original)

        let restEnds = Date(timeIntervalSince1970: Date().timeIntervalSince1970 + 45)
        FitLogIntentBridge.publishBorniteRestEndsAt(restEnds)
        let loadedRest = FitLogIntentBridge.loadBorniteRestEndsAt()
        #expect(loadedRest != nil)
        #expect(BorniteAskFitLog.remainingRestSeconds(restEndsAt: loadedRest) != nil)

        FitLogIntentBridge.publishBorniteRestEndsAt(Date().addingTimeInterval(-5))
        #expect(FitLogIntentBridge.loadBorniteRestEndsAt() == nil)

        FitLogIntentBridge.queueUseThisWorkoutLastFailureRestTime()
        #expect(FitLogIntentBridge.consumePendingUseThisWorkoutLastFailureRestTime())
        #expect(FitLogIntentBridge.consumePendingUseThisWorkoutLastFailureRestTime() == false)
    }

    // MARK: - Fixtures

    private func workoutExercise(
        _ name: String,
        _ exerciseId: UUID,
        _ recommendedSets: Int,
        _ recommendedReps: String,
        _ rest: Int,
        _ cardio: CardioPrescription?
    ) -> WorkoutExercise {
        WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(
                exerciseId: exerciseId,
                nameAtTimeOfLog: name
            )),
            defaultRestTime: rest,
            recommendedSets: recommendedSets,
            recommendedReps: recommendedReps,
            cardioPrescription: cardio
        )
    }

    private func session(
        name: String,
        endedAt: Date?,
        duration: Int,
        activeExerciseIds: [UUID] = [],
        completedExerciseIds: [UUID] = [],
        exercises: [(String, UUID, Int, String, Int, CardioPrescription?, [LoggedSet])]
    ) -> WorkoutSession {
        let logs: [ExerciseLog] = exercises.map { exerciseName, exerciseId, recommendedSets, recommendedReps, rest, cardio, sets in
            ExerciseLog(
                id: UUID(),
                workoutExercise: workoutExercise(
                    exerciseName,
                    exerciseId,
                    recommendedSets,
                    recommendedReps,
                    rest,
                    cardio
                ),
                loggedSets: sets
            )
        }
        let workout = Workout(id: UUID(), name: name, exercises: logs.map(\.workoutExercise))
        let end = endedAt
        let start: Date
        if let end {
            start = end.addingTimeInterval(TimeInterval(-duration))
        } else {
            start = Date().addingTimeInterval(TimeInterval(-duration))
        }
        return WorkoutSession(
            id: UUID(),
            workout: workout,
            startTime: start,
            endTime: end,
            exerciseLogs: logs,
            activeExerciseIds: activeExerciseIds,
            completedExerciseIds: completedExerciseIds
        )
    }
}

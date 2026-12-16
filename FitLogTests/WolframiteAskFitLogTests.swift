//
//  WolframiteAskFitLogTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct WolframiteAskFitLogTests {

    @Test func lastTimedRestIgnoresWarmupWorkingDropSetFailureAmrapAndSkipsCardio() {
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
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 6,
                            restTime: 80,
                            timestamp: Date().addingTimeInterval(-22),
                            setType: .failure
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 155,
                            reps: 15,
                            restTime: 95,
                            timestamp: Date().addingTimeInterval(-21),
                            setType: .amrap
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
                            reps: 0,
                            restTime: 75,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .timed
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
                            setType: .timed,
                            cardioMetrics: CardioMetrics(durationSec: 45 * 60)
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = WolframiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Push A")
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.lastTimedRestSeconds == 75)
        #expect(snapshot.lastTimedRestExerciseName == "Incline Press")
        #expect(snapshot.timedSetsLogged == 1)
        #expect(snapshot.canUseLastTimedRest)
        #expect(WolframiteAskFitLog.lastTimedRestTargetSeconds(snapshot: snapshot) == 75)
        #expect(
            WolframiteAskFitLog.useThisWorkoutLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute, 15 seconds."
        )
        #expect(
            WolframiteAskFitLog.thisWorkoutLastTimedRestDialog(snapshot: snapshot)
                == "Last timed rest this workout was 1 minute, 15 seconds on Incline Press."
        )
        #expect(
            WolframiteAskFitLog.thisWorkoutTimedSetsLoggedDialog(snapshot: snapshot)
                == "1 timed set logged this workout."
        )
    }

    @Test func workingOnlyDoesNotBorrowWorkingRestAsTimed() {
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
        let snapshot = WolframiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastTimedRestSeconds == nil)
        #expect(snapshot.timedSetsLogged == 0)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            WolframiteAskFitLog.useThisWorkoutLastTimedRestDialog(snapshot: snapshot, now: now)
                == WolframiteAskFitLog.noTimedRestDialog
        )
        #expect(
            WolframiteAskFitLog.thisWorkoutLastTimedRestDialog(snapshot: snapshot)
                == WolframiteAskFitLog.noTimedRestDialog
        )
        #expect(
            WolframiteAskFitLog.thisWorkoutTimedSetsLoggedDialog(snapshot: snapshot)
                == WolframiteAskFitLog.noTimedSetsDialog
        )
    }

    @Test func warmupOnlyDoesNotBorrowWarmupRestAsTimed() {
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
        let snapshot = WolframiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastTimedRestSeconds == nil)
        #expect(snapshot.timedSetsLogged == 0)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            WolframiteAskFitLog.thisWorkoutLastTimedRestDialog(snapshot: snapshot)
                == WolframiteAskFitLog.noTimedRestDialog
        )
    }

    @Test func dropSetAndDropSegmentsDoNotCountAsTimed() {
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
        let snapshot = WolframiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastTimedRestSeconds == nil)
        #expect(snapshot.timedSetsLogged == 0)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            WolframiteAskFitLog.thisWorkoutLastTimedRestDialog(snapshot: snapshot)
                == WolframiteAskFitLog.noTimedRestDialog
        )
    }

    @Test func failureAmrapAndIntervalRestDoNotCountAsTimed() {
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
                            restTime: 95,
                            timestamp: Date().addingTimeInterval(-30),
                            setType: .failure
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 155,
                            reps: 15,
                            restTime: 85,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .amrap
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
        let snapshot = WolframiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastTimedRestSeconds == nil)
        #expect(snapshot.timedSetsLogged == 0)
        #expect(snapshot.canUseLastTimedRest == false)
    }

    @Test func laterTimedRestBeatsEarlierOnAnyRow() {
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
                            reps: 0,
                            restTime: 40,
                            timestamp: Date().addingTimeInterval(-30),
                            setType: .timed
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
                            reps: 0,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .timed
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = WolframiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastTimedRestSeconds == 90)
        #expect(snapshot.lastTimedRestExerciseName == "Incline Press")
        #expect(snapshot.timedSetsLogged == 2)
        #expect(
            WolframiteAskFitLog.thisWorkoutLastTimedRestDialog(snapshot: snapshot)
                == "Last timed rest this workout was 1 minute, 30 seconds on Incline Press."
        )
        #expect(
            WolframiteAskFitLog.useThisWorkoutLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute, 30 seconds."
        )
        #expect(
            WolframiteAskFitLog.thisWorkoutTimedSetsLoggedDialog(snapshot: snapshot)
                == "2 timed sets logged this workout."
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
                            reps: 0,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .timed
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let idle = WolframiteAskFitLog.querySnapshot(inProgress: live, restEndsAt: nil, now: now)
        #expect(idle.canUseLastTimedRest == false)
        #expect(
            WolframiteAskFitLog.useThisWorkoutLastTimedRestDialog(snapshot: idle, now: now)
                == WolframiteAskFitLog.noRestTimerDialog
        )
        #expect(
            WolframiteAskFitLog.thisWorkoutLastTimedRestDialog(snapshot: idle)
                == "Last timed rest this workout was 1 minute, 30 seconds on Bench Press."
        )
        #expect(
            WolframiteAskFitLog.thisWorkoutTimedSetsLoggedDialog(snapshot: idle)
                == "1 timed set logged this workout."
        )

        let expired = WolframiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(-5),
            now: now
        )
        #expect(expired.canUseLastTimedRest == false)
        #expect(
            WolframiteAskFitLog.useThisWorkoutLastTimedRestDialog(snapshot: expired, now: now)
                == WolframiteAskFitLog.noRestTimerDialog
        )
    }

    @Test func remainingOneSecondCanUseLastTimedRestWithoutStartingRest() {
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
                            reps: 0,
                            restTime: 210,
                            timestamp: Date(),
                            setType: .timed
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = WolframiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(1),
            now: now
        )
        #expect(snapshot.canUseLastTimedRest)
        #expect(WolframiteAskFitLog.lastTimedRestTargetSeconds(snapshot: snapshot) == 210)
        #expect(
            WolframiteAskFitLog.useThisWorkoutLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Rest now 3 minutes, 30 seconds."
        )
    }

    @Test func timedRestAboveCapStopsAtTenMinutesAndDoesNotSkip() {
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
                            reps: 0,
                            restTime: 900,
                            timestamp: Date(),
                            setType: .timed
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = WolframiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastTimedRestSeconds == 900)
        #expect(WolframiteAskFitLog.lastTimedRestTargetSeconds(snapshot: snapshot) == 600)
        #expect(
            WolframiteAskFitLog.useThisWorkoutLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Rest now 10 minutes."
        )
        #expect(snapshot.canUseLastTimedRest)
    }

    @Test func zeroTimedRestSkipsThatSetForRestButStillCountsTheSet() {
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
                            reps: 0,
                            restTime: 60,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .timed
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 155,
                            reps: 0,
                            restTime: 0,
                            timestamp: Date(),
                            setType: .timed
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = WolframiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastTimedRestSeconds == 60)
        #expect(snapshot.timedSetsLogged == 2)
        #expect(WolframiteAskFitLog.lastTimedRestTargetSeconds(snapshot: snapshot) == 60)
        #expect(
            WolframiteAskFitLog.useThisWorkoutLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute."
        )
        #expect(
            WolframiteAskFitLog.thisWorkoutTimedSetsLoggedDialog(snapshot: snapshot)
                == "2 timed sets logged this workout."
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
                            reps: 0,
                            restTime: 75,
                            timestamp: Date(),
                            setType: .timed
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let finishedSnapshot = WolframiteAskFitLog.querySnapshot(
            inProgress: finished,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(finishedSnapshot.inProgressWorkoutName == nil)
        #expect(finishedSnapshot.canUseLastTimedRest == false)
        #expect(
            WolframiteAskFitLog.useThisWorkoutLastTimedRestDialog(snapshot: finishedSnapshot, now: now)
                == WolframiteAskFitLog.noInProgressDialog
        )
        #expect(
            WolframiteAskFitLog.thisWorkoutLastTimedRestDialog(snapshot: finishedSnapshot)
                == WolframiteAskFitLog.noInProgressDialog
        )
        #expect(
            WolframiteAskFitLog.thisWorkoutTimedSetsLoggedDialog(snapshot: finishedSnapshot)
                == WolframiteAskFitLog.noInProgressDialog
        )

        let missing = WolframiteAskFitLog.querySnapshot(inProgress: nil, restEndsAt: nil)
        #expect(
            WolframiteAskFitLog.thisWorkoutTimedSetsLoggedDialog(snapshot: missing)
                == WolframiteAskFitLog.noInProgressDialog
        )
    }

    @Test func openPlaceholderDoesNotInventTimedRestFromTheSlot() {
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
                            reps: 0,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .timed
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
        let snapshot = WolframiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.lastTimedRestSeconds == nil)
        #expect(snapshot.timedSetsLogged == 0)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            WolframiteAskFitLog.thisWorkoutLastTimedRestDialog(snapshot: snapshot)
                == "Push A still has an open slot."
        )
        #expect(
            WolframiteAskFitLog.useThisWorkoutLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Push A still has an open slot."
        )
        #expect(
            WolframiteAskFitLog.thisWorkoutTimedSetsLoggedDialog(snapshot: snapshot)
                == "Push A still has an open slot."
        )
    }

    @Test func timedRestStillAppliesWhenLaterRowsAreIncomplete() {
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
                            reps: 0,
                            restTime: 75,
                            timestamp: Date(),
                            setType: .timed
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
        let snapshot = WolframiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.isReadyToFinish == false)
        #expect(snapshot.canUseLastTimedRest)
        #expect(snapshot.timedSetsLogged == 1)
        #expect(
            WolframiteAskFitLog.thisWorkoutTimedSetsLoggedDialog(snapshot: snapshot)
                == "1 timed set logged this workout."
        )
        #expect(
            WolframiteAskFitLog.useThisWorkoutLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute, 15 seconds."
        )
    }

    @Test func noFocusDoesNotBlockThisWorkoutTimedRest() {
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
                            reps: 0,
                            restTime: 50,
                            timestamp: Date(),
                            setType: .timed
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = WolframiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == nil)
        #expect(snapshot.canUseLastTimedRest)
        #expect(snapshot.lastTimedRestSeconds == 50)
        #expect(
            WolframiteAskFitLog.useThisWorkoutLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Rest now 50 seconds."
        )
    }

    @Test func wolframiteSessionSnapshotRoundTripsThroughIntentBridge() {
        let original = FitLogIntentBridge.WolframiteSessionSnapshot(
            inProgressWorkoutName: "Push A",
            focusedExerciseName: "Bench Press",
            focusedIsIncomplete: true,
            lastTimedRestSeconds: 40,
            lastTimedRestExerciseName: "Bench Press",
            timedSetsLogged: 2,
            canUseLastTimedRest: true,
            restEndsAtEpoch: 1_700_000_090,
            hasOpenPlaceholder: false,
            isReadyToFinish: false
        )
        FitLogIntentBridge.publishWolframiteSessionSnapshot(original)
        let loaded = FitLogIntentBridge.loadWolframiteSessionSnapshot()
        #expect(loaded == original)

        let restEnds = Date(timeIntervalSince1970: Date().timeIntervalSince1970 + 45)
        FitLogIntentBridge.publishWolframiteRestEndsAt(restEnds)
        let loadedRest = FitLogIntentBridge.loadWolframiteRestEndsAt()
        #expect(loadedRest != nil)
        #expect(WolframiteAskFitLog.remainingRestSeconds(restEndsAt: loadedRest) != nil)

        FitLogIntentBridge.publishWolframiteRestEndsAt(Date().addingTimeInterval(-5))
        #expect(FitLogIntentBridge.loadWolframiteRestEndsAt() == nil)

        FitLogIntentBridge.queueUseThisWorkoutLastTimedRestTime()
        #expect(FitLogIntentBridge.consumePendingUseThisWorkoutLastTimedRestTime())
        #expect(FitLogIntentBridge.consumePendingUseThisWorkoutLastTimedRestTime() == false)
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

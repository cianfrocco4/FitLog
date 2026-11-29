//
//  SpheneAskFitLogTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct SpheneAskFitLogTests {

    @Test func previousLastWarmupRestIgnoresFocusedAndSkipsWorkingOnPrevious() {
        let benchId = UUID()
        let inclineId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 600,
            activeExerciseIds: [inclineId],
            completedExerciseIds: [benchId],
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
                            weight: 115,
                            reps: 8,
                            restTime: 50,
                            timestamp: Date().addingTimeInterval(-60),
                            setType: .warmup
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 180,
                            timestamp: Date().addingTimeInterval(-30),
                            setType: .working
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
                            timestamp: Date(),
                            setType: .warmup
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = SpheneAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Push A")
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.previousExerciseName == "Bench Press")
        #expect(snapshot.lastWarmupRestSeconds == 50)
        #expect(snapshot.lastWarmupRestExerciseName == "Bench Press")
        #expect(snapshot.warmupSetsLogged == 2)
        #expect(snapshot.canUseLastWarmupRest)
        #expect(SpheneAskFitLog.lastWarmupRestTargetSeconds(snapshot: snapshot) == 50)
        #expect(
            SpheneAskFitLog.usePreviousExerciseLastWarmupRestDialog(snapshot: snapshot, now: now)
                == "Rest now 50 seconds."
        )
        #expect(
            SpheneAskFitLog.previousExerciseLastWarmupRestDialog(snapshot: snapshot)
                == "Last warmup rest previous exercise was 50 seconds on Bench Press."
        )
        #expect(
            SpheneAskFitLog.previousExerciseWarmupSetsLoggedDialog(snapshot: snapshot)
                == "2 warmup sets logged on Bench Press."
        )
    }

    @Test func previousWorkingOnlyDoesNotBorrowLastWarmupRestFromFocusedOrTwoBack() {
        let flyId = UUID()
        let benchId = UUID()
        let inclineId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 600,
            activeExerciseIds: [inclineId],
            completedExerciseIds: [flyId, benchId],
            exercises: [
                (
                    "Chest Fly",
                    flyId,
                    3,
                    "12",
                    60,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 40,
                            reps: 12,
                            restTime: 90,
                            timestamp: Date().addingTimeInterval(-120),
                            setType: .warmup
                        )
                    ]
                ),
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
                            restTime: 40,
                            timestamp: Date().addingTimeInterval(-10),
                            setType: .working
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
                            timestamp: Date(),
                            setType: .warmup
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = SpheneAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.previousExerciseName == "Bench Press")
        #expect(snapshot.lastWarmupRestSeconds == nil)
        #expect(snapshot.warmupSetsLogged == 0)
        #expect(snapshot.canUseLastWarmupRest == false)
        #expect(
            SpheneAskFitLog.usePreviousExerciseLastWarmupRestDialog(snapshot: snapshot, now: now)
                == SpheneAskFitLog.noWarmupRestDialog
        )
        #expect(
            SpheneAskFitLog.previousExerciseLastWarmupRestDialog(snapshot: snapshot)
                == SpheneAskFitLog.noWarmupRestDialog
        )
        #expect(
            SpheneAskFitLog.previousExerciseWarmupSetsLoggedDialog(snapshot: snapshot)
                == SpheneAskFitLog.noWarmupSetsDialog
        )
    }

    @Test func laterWarmupRestOnPreviousRowBeatsEarlierOnSameRow() {
        let benchId = UUID()
        let inclineId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [inclineId],
            completedExerciseIds: [benchId],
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
                            weight: 95,
                            reps: 8,
                            restTime: 60,
                            timestamp: Date().addingTimeInterval(-30),
                            setType: .warmup
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 115,
                            reps: 8,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .warmup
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
                            weight: 95,
                            reps: 10,
                            restTime: 45,
                            timestamp: Date(),
                            setType: .warmup
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = SpheneAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastWarmupRestSeconds == 90)
        #expect(snapshot.warmupSetsLogged == 2)
        #expect(
            SpheneAskFitLog.previousExerciseLastWarmupRestDialog(snapshot: snapshot)
                == "Last warmup rest previous exercise was 1 minute, 30 seconds on Bench Press."
        )
        #expect(
            SpheneAskFitLog.previousExerciseWarmupSetsLoggedDialog(snapshot: snapshot)
                == "2 warmup sets logged on Bench Press."
        )
        #expect(
            SpheneAskFitLog.usePreviousExerciseLastWarmupRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute, 30 seconds."
        )
    }

    @Test func previousCardioDoesNotInventWarmupRestOrWarmupSets() {
        let zone2Id = UUID()
        let benchId = UUID()
        let live = session(
            name: "Mixed",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [benchId],
            completedExerciseIds: [zone2Id],
            exercises: [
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
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .warmup,
                            cardioMetrics: CardioMetrics(durationSec: 45 * 60)
                        )
                    ]
                ),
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
        let snapshot = SpheneAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Bench Press")
        #expect(snapshot.previousExerciseName == "Zone 2")
        #expect(snapshot.lastWarmupRestSeconds == nil)
        #expect(snapshot.warmupSetsLogged == 0)
        #expect(snapshot.canUseLastWarmupRest == false)
        #expect(
            SpheneAskFitLog.usePreviousExerciseLastWarmupRestDialog(snapshot: snapshot, now: now)
                == SpheneAskFitLog.noWarmupRestDialog
        )
        #expect(
            SpheneAskFitLog.previousExerciseWarmupSetsLoggedDialog(snapshot: snapshot)
                == SpheneAskFitLog.noWarmupSetsDialog
        )
    }

    @Test func idleAndExpiredRestDoNotInventAStart() {
        let benchId = UUID()
        let inclineId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [inclineId],
            completedExerciseIds: [benchId],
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
                ),
                (
                    "Incline Press",
                    inclineId,
                    4,
                    "10",
                    150,
                    nil,
                    []
                )
            ]
        )
        let now = Date()
        let idle = SpheneAskFitLog.querySnapshot(inProgress: live, restEndsAt: nil, now: now)
        #expect(idle.canUseLastWarmupRest == false)
        #expect(
            SpheneAskFitLog.usePreviousExerciseLastWarmupRestDialog(snapshot: idle, now: now)
                == SpheneAskFitLog.noRestTimerDialog
        )
        #expect(
            SpheneAskFitLog.previousExerciseLastWarmupRestDialog(snapshot: idle)
                == "Last warmup rest previous exercise was 1 minute, 30 seconds on Bench Press."
        )
        #expect(
            SpheneAskFitLog.previousExerciseWarmupSetsLoggedDialog(snapshot: idle)
                == "1 warmup set logged on Bench Press."
        )

        let expired = SpheneAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(-5),
            now: now
        )
        #expect(expired.canUseLastWarmupRest == false)
        #expect(
            SpheneAskFitLog.usePreviousExerciseLastWarmupRestDialog(snapshot: expired, now: now)
                == SpheneAskFitLog.noRestTimerDialog
        )
    }

    @Test func remainingOneSecondCanUsePreviousLastWarmupRestWithoutStartingRest() {
        let benchId = UUID()
        let inclineId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [inclineId],
            completedExerciseIds: [benchId],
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
                            restTime: 210,
                            timestamp: Date(),
                            setType: .warmup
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
        let snapshot = SpheneAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(1),
            now: now
        )
        #expect(snapshot.canUseLastWarmupRest)
        #expect(SpheneAskFitLog.lastWarmupRestTargetSeconds(snapshot: snapshot) == 210)
        #expect(
            SpheneAskFitLog.usePreviousExerciseLastWarmupRestDialog(snapshot: snapshot, now: now)
                == "Rest now 3 minutes, 30 seconds."
        )
    }

    @Test func warmupRestAboveCapStopsAtTenMinutesAndDoesNotSkip() {
        let benchId = UUID()
        let inclineId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [inclineId],
            completedExerciseIds: [benchId],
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
                            restTime: 900,
                            timestamp: Date(),
                            setType: .warmup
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
        let snapshot = SpheneAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastWarmupRestSeconds == 900)
        #expect(SpheneAskFitLog.lastWarmupRestTargetSeconds(snapshot: snapshot) == 600)
        #expect(
            SpheneAskFitLog.usePreviousExerciseLastWarmupRestDialog(snapshot: snapshot, now: now)
                == "Rest now 10 minutes."
        )
        #expect(snapshot.canUseLastWarmupRest)
    }

    @Test func zeroWarmupRestSkipsThatSetForRestButStillCountsTheSet() {
        let benchId = UUID()
        let inclineId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [inclineId],
            completedExerciseIds: [benchId],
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
                            restTime: 60,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .warmup
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 115,
                            reps: 8,
                            restTime: 0,
                            timestamp: Date(),
                            setType: .warmup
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
                    []
                )
            ]
        )
        let now = Date()
        let snapshot = SpheneAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastWarmupRestSeconds == 60)
        #expect(snapshot.warmupSetsLogged == 2)
        #expect(SpheneAskFitLog.lastWarmupRestTargetSeconds(snapshot: snapshot) == 60)
        #expect(
            SpheneAskFitLog.usePreviousExerciseLastWarmupRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute."
        )
        #expect(
            SpheneAskFitLog.previousExerciseWarmupSetsLoggedDialog(snapshot: snapshot)
                == "2 warmup sets logged on Bench Press."
        )
    }

    @Test func finishedAndMissingSessionsStayQuiet() {
        let benchId = UUID()
        let inclineId = UUID()
        let finished = session(
            name: "Push A",
            endedAt: Date(),
            duration: 600,
            activeExerciseIds: [inclineId],
            completedExerciseIds: [benchId, inclineId],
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
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .warmup
                        )
                    ]
                ),
                (
                    "Incline Press",
                    inclineId,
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
        let finishedSnapshot = SpheneAskFitLog.querySnapshot(
            inProgress: finished,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(finishedSnapshot.inProgressWorkoutName == nil)
        #expect(finishedSnapshot.canUseLastWarmupRest == false)
        #expect(
            SpheneAskFitLog.usePreviousExerciseLastWarmupRestDialog(snapshot: finishedSnapshot, now: now)
                == SpheneAskFitLog.noInProgressDialog
        )
        #expect(
            SpheneAskFitLog.previousExerciseLastWarmupRestDialog(snapshot: finishedSnapshot)
                == SpheneAskFitLog.noInProgressDialog
        )
        #expect(
            SpheneAskFitLog.previousExerciseWarmupSetsLoggedDialog(snapshot: finishedSnapshot)
                == SpheneAskFitLog.noInProgressDialog
        )

        let missing = SpheneAskFitLog.querySnapshot(inProgress: nil, restEndsAt: nil)
        #expect(
            SpheneAskFitLog.previousExerciseWarmupSetsLoggedDialog(snapshot: missing)
                == SpheneAskFitLog.noInProgressDialog
        )
    }

    @Test func noExerciseInFocusStaysQuietEvenWhenEarlierRowsHaveWarmupRest() {
        let benchId = UUID()
        let inclineId = UUID()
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
                            weight: 95,
                            reps: 8,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .warmup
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
        let snapshot = SpheneAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == nil)
        #expect(snapshot.previousExerciseName == nil)
        #expect(snapshot.canUseLastWarmupRest == false)
        #expect(
            SpheneAskFitLog.usePreviousExerciseLastWarmupRestDialog(snapshot: snapshot, now: now)
                == SpheneAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            SpheneAskFitLog.previousExerciseLastWarmupRestDialog(snapshot: snapshot)
                == SpheneAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            SpheneAskFitLog.previousExerciseWarmupSetsLoggedDialog(snapshot: snapshot)
                == SpheneAskFitLog.noExerciseInFocusDialog
        )
    }

    @Test func firstFocusedExerciseHasNoPrevious() {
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
        let snapshot = SpheneAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Bench Press")
        #expect(snapshot.previousExerciseName == nil)
        #expect(snapshot.canUseLastWarmupRest == false)
        #expect(
            SpheneAskFitLog.usePreviousExerciseLastWarmupRestDialog(snapshot: snapshot, now: now)
                == SpheneAskFitLog.noPreviousExerciseDialog
        )
        #expect(
            SpheneAskFitLog.previousExerciseLastWarmupRestDialog(snapshot: snapshot)
                == SpheneAskFitLog.noPreviousExerciseDialog
        )
        #expect(
            SpheneAskFitLog.previousExerciseWarmupSetsLoggedDialog(snapshot: snapshot)
                == SpheneAskFitLog.noPreviousExerciseDialog
        )
    }

    @Test func openSlotAsPreviousDoesNotSkipToTwoBack() {
        let flyId = UUID()
        let inclineId = UUID()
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
        let fly = workoutExercise("Chest Fly", flyId, 3, "12", 60, nil)
        let incline = workoutExercise("Incline Press", inclineId, 4, "10", 90, nil)
        let live = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push A", exercises: [fly, openSlot, incline]),
            startTime: Date().addingTimeInterval(-200),
            exerciseLogs: [
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: fly,
                    loggedSets: [
                        LoggedSet(
                            id: UUID(),
                            weight: 40,
                            reps: 12,
                            restTime: 90,
                            timestamp: Date().addingTimeInterval(-40),
                            setType: .warmup
                        )
                    ]
                ),
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: openSlot,
                    loggedSets: []
                ),
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: incline,
                    loggedSets: []
                )
            ],
            activeExerciseIds: [inclineId]
        )
        let now = Date()
        let snapshot = SpheneAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.previousIsPlaceholder)
        #expect(snapshot.lastWarmupRestSeconds == nil)
        #expect(snapshot.canUseLastWarmupRest == false)
        #expect(
            SpheneAskFitLog.previousExerciseLastWarmupRestDialog(snapshot: snapshot)
                == "Push A still has an open slot."
        )
        #expect(
            SpheneAskFitLog.usePreviousExerciseLastWarmupRestDialog(snapshot: snapshot, now: now)
                == "Push A still has an open slot."
        )
    }

    @Test func previousWarmupRestStillAppliesWhenFocusedIsIncomplete() {
        let benchId = UUID()
        let inclineId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [inclineId],
            completedExerciseIds: [benchId],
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
                            setType: .working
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
        let snapshot = SpheneAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.isReadyToFinish == false)
        #expect(snapshot.canUseLastWarmupRest)
        #expect(snapshot.warmupSetsLogged == 1)
        #expect(
            SpheneAskFitLog.previousExerciseWarmupSetsLoggedDialog(snapshot: snapshot)
                == "1 warmup set logged on Bench Press."
        )
        #expect(
            SpheneAskFitLog.usePreviousExerciseLastWarmupRestDialog(snapshot: snapshot, now: now)
                == "Rest now 45 seconds."
        )
    }

    @Test func spheneSessionSnapshotRoundTripsThroughIntentBridge() {
        let original = FitLogIntentBridge.SpheneSessionSnapshot(
            inProgressWorkoutName: "Push A",
            focusedExerciseName: "Incline Press",
            focusedIsIncomplete: true,
            focusedIsPlaceholder: false,
            previousExerciseName: "Bench Press",
            previousIsIncomplete: false,
            previousIsPlaceholder: false,
            lastWarmupRestSeconds: 50,
            lastWarmupRestExerciseName: "Bench Press",
            warmupSetsLogged: 2,
            canUseLastWarmupRest: true,
            restEndsAtEpoch: 1_700_000_090,
            hasOpenPlaceholder: false,
            isReadyToFinish: false
        )
        FitLogIntentBridge.publishSpheneSessionSnapshot(original)
        let loaded = FitLogIntentBridge.loadSpheneSessionSnapshot()
        #expect(loaded == original)

        let restEnds = Date(timeIntervalSince1970: Date().timeIntervalSince1970 + 45)
        FitLogIntentBridge.publishSpheneRestEndsAt(restEnds)
        let loadedRest = FitLogIntentBridge.loadSpheneRestEndsAt()
        #expect(loadedRest != nil)
        #expect(SpheneAskFitLog.remainingRestSeconds(restEndsAt: loadedRest) != nil)

        FitLogIntentBridge.publishSpheneRestEndsAt(Date().addingTimeInterval(-5))
        #expect(FitLogIntentBridge.loadSpheneRestEndsAt() == nil)

        FitLogIntentBridge.queueUsePreviousExerciseLastWarmupRestTime()
        #expect(FitLogIntentBridge.consumePendingUsePreviousExerciseLastWarmupRestTime())
        #expect(FitLogIntentBridge.consumePendingUsePreviousExerciseLastWarmupRestTime() == false)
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

//
//  AndalusiteAskFitLogTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct AndalusiteAskFitLogTests {

    @Test func nextLastWarmupRestIgnoresFocusedAndSkipsWorkingOnNext() {
        let benchId = UUID()
        let inclineId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 600,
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
                            restTime: 75,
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
                    120,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 95,
                            reps: 10,
                            restTime: 40,
                            timestamp: Date().addingTimeInterval(-90),
                            setType: .warmup
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 115,
                            reps: 10,
                            restTime: 50,
                            timestamp: Date().addingTimeInterval(-60),
                            setType: .warmup
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 10,
                            restTime: 180,
                            timestamp: Date().addingTimeInterval(-30),
                            setType: .working
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = AndalusiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Push A")
        #expect(snapshot.focusedExerciseName == "Bench Press")
        #expect(snapshot.nextExerciseName == "Incline Press")
        #expect(snapshot.lastWarmupRestSeconds == 50)
        #expect(snapshot.lastWarmupRestExerciseName == "Incline Press")
        #expect(snapshot.warmupSetsLogged == 2)
        #expect(snapshot.canUseLastWarmupRest)
        #expect(AndalusiteAskFitLog.lastWarmupRestTargetSeconds(snapshot: snapshot) == 50)
        #expect(
            AndalusiteAskFitLog.useNextExerciseLastWarmupRestDialog(snapshot: snapshot, now: now)
                == "Rest now 50 seconds."
        )
        #expect(
            AndalusiteAskFitLog.nextExerciseLastWarmupRestDialog(snapshot: snapshot)
                == "Last warmup rest next exercise was 50 seconds on Incline Press."
        )
        #expect(
            AndalusiteAskFitLog.nextExerciseWarmupSetsLoggedDialog(snapshot: snapshot)
                == "2 warmup sets logged on Incline Press."
        )
    }

    @Test func nextWorkingOnlyDoesNotBorrowLastWarmupRestFromFocusedOrTwoAhead() {
        let benchId = UUID()
        let inclineId = UUID()
        let flyId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 600,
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
                            restTime: 75,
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
                    120,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 10,
                            restTime: 40,
                            timestamp: Date().addingTimeInterval(-10),
                            setType: .working
                        )
                    ]
                ),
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
                )
            ]
        )
        let now = Date()
        let snapshot = AndalusiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Bench Press")
        #expect(snapshot.nextExerciseName == "Incline Press")
        #expect(snapshot.lastWarmupRestSeconds == nil)
        #expect(snapshot.warmupSetsLogged == 0)
        #expect(snapshot.canUseLastWarmupRest == false)
        #expect(
            AndalusiteAskFitLog.useNextExerciseLastWarmupRestDialog(snapshot: snapshot, now: now)
                == AndalusiteAskFitLog.noWarmupRestDialog
        )
        #expect(
            AndalusiteAskFitLog.nextExerciseLastWarmupRestDialog(snapshot: snapshot)
                == AndalusiteAskFitLog.noWarmupRestDialog
        )
        #expect(
            AndalusiteAskFitLog.nextExerciseWarmupSetsLoggedDialog(snapshot: snapshot)
                == AndalusiteAskFitLog.noWarmupSetsDialog
        )
    }

    @Test func laterWarmupRestOnNextRowBeatsEarlierOnSameRow() {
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
                    4,
                    "8",
                    90,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 45,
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
                    150,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 95,
                            reps: 10,
                            restTime: 60,
                            timestamp: Date().addingTimeInterval(-30),
                            setType: .warmup
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 115,
                            reps: 10,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .warmup
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = AndalusiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastWarmupRestSeconds == 90)
        #expect(snapshot.warmupSetsLogged == 2)
        #expect(
            AndalusiteAskFitLog.nextExerciseLastWarmupRestDialog(snapshot: snapshot)
                == "Last warmup rest next exercise was 1 minute, 30 seconds on Incline Press."
        )
        #expect(
            AndalusiteAskFitLog.nextExerciseWarmupSetsLoggedDialog(snapshot: snapshot)
                == "2 warmup sets logged on Incline Press."
        )
        #expect(
            AndalusiteAskFitLog.useNextExerciseLastWarmupRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute, 30 seconds."
        )
    }

    @Test func nextCardioDoesNotInventWarmupRestOrWarmupSets() {
        let benchId = UUID()
        let zone2Id = UUID()
        let live = session(
            name: "Mixed",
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
                            weight: 185,
                            reps: 8,
                            restTime: 120,
                            timestamp: Date(),
                            setType: .working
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
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .warmup,
                            cardioMetrics: CardioMetrics(durationSec: 45 * 60)
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = AndalusiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Bench Press")
        #expect(snapshot.nextExerciseName == "Zone 2")
        #expect(snapshot.lastWarmupRestSeconds == nil)
        #expect(snapshot.warmupSetsLogged == 0)
        #expect(snapshot.canUseLastWarmupRest == false)
        #expect(
            AndalusiteAskFitLog.useNextExerciseLastWarmupRestDialog(snapshot: snapshot, now: now)
                == AndalusiteAskFitLog.noWarmupRestDialog
        )
        #expect(
            AndalusiteAskFitLog.nextExerciseWarmupSetsLoggedDialog(snapshot: snapshot)
                == AndalusiteAskFitLog.noWarmupSetsDialog
        )
    }

    @Test func idleAndExpiredRestDoNotInventAStart() {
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
                    []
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
                            restTime: 90,
                            timestamp: Date(),
                            setType: .warmup
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let idle = AndalusiteAskFitLog.querySnapshot(inProgress: live, restEndsAt: nil, now: now)
        #expect(idle.canUseLastWarmupRest == false)
        #expect(
            AndalusiteAskFitLog.useNextExerciseLastWarmupRestDialog(snapshot: idle, now: now)
                == AndalusiteAskFitLog.noRestTimerDialog
        )
        #expect(
            AndalusiteAskFitLog.nextExerciseLastWarmupRestDialog(snapshot: idle)
                == "Last warmup rest next exercise was 1 minute, 30 seconds on Incline Press."
        )

        let expired = AndalusiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(-5),
            now: now
        )
        #expect(expired.canUseLastWarmupRest == false)
        #expect(
            AndalusiteAskFitLog.useNextExerciseLastWarmupRestDialog(snapshot: expired, now: now)
                == AndalusiteAskFitLog.noRestTimerDialog
        )
    }

    @Test func remainingOneSecondCanUseNextLastWarmupRestWithoutStartingRest() {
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
                    []
                ),
                (
                    "Incline Press",
                    inclineId,
                    4,
                    "10",
                    90,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 95,
                            reps: 10,
                            restTime: 210,
                            timestamp: Date(),
                            setType: .warmup
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = AndalusiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(1),
            now: now
        )
        #expect(snapshot.canUseLastWarmupRest)
        #expect(AndalusiteAskFitLog.lastWarmupRestTargetSeconds(snapshot: snapshot) == 210)
        #expect(
            AndalusiteAskFitLog.useNextExerciseLastWarmupRestDialog(snapshot: snapshot, now: now)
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
                    []
                ),
                (
                    "Incline Press",
                    inclineId,
                    4,
                    "10",
                    90,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 95,
                            reps: 10,
                            restTime: 900,
                            timestamp: Date(),
                            setType: .warmup
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = AndalusiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastWarmupRestSeconds == 900)
        #expect(AndalusiteAskFitLog.lastWarmupRestTargetSeconds(snapshot: snapshot) == 600)
        #expect(
            AndalusiteAskFitLog.useNextExerciseLastWarmupRestDialog(snapshot: snapshot, now: now)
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
                    []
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
                            restTime: 60,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .warmup
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 115,
                            reps: 10,
                            restTime: 0,
                            timestamp: Date(),
                            setType: .warmup
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = AndalusiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastWarmupRestSeconds == 60)
        #expect(snapshot.warmupSetsLogged == 2)
        #expect(AndalusiteAskFitLog.lastWarmupRestTargetSeconds(snapshot: snapshot) == 60)
        #expect(
            AndalusiteAskFitLog.useNextExerciseLastWarmupRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute."
        )
        #expect(
            AndalusiteAskFitLog.nextExerciseWarmupSetsLoggedDialog(snapshot: snapshot)
                == "2 warmup sets logged on Incline Press."
        )
    }

    @Test func finishedAndMissingSessionsStayQuiet() {
        let benchId = UUID()
        let inclineId = UUID()
        let finished = session(
            name: "Push A",
            endedAt: Date(),
            duration: 600,
            activeExerciseIds: [benchId],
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
                            weight: 185,
                            reps: 8,
                            restTime: 90,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .working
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
        let finishedSnapshot = AndalusiteAskFitLog.querySnapshot(
            inProgress: finished,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(finishedSnapshot.inProgressWorkoutName == nil)
        #expect(finishedSnapshot.canUseLastWarmupRest == false)
        #expect(
            AndalusiteAskFitLog.useNextExerciseLastWarmupRestDialog(snapshot: finishedSnapshot, now: now)
                == AndalusiteAskFitLog.noInProgressDialog
        )
        #expect(
            AndalusiteAskFitLog.nextExerciseLastWarmupRestDialog(snapshot: finishedSnapshot)
                == AndalusiteAskFitLog.noInProgressDialog
        )
        #expect(
            AndalusiteAskFitLog.nextExerciseWarmupSetsLoggedDialog(snapshot: finishedSnapshot)
                == AndalusiteAskFitLog.noInProgressDialog
        )

        let missing = AndalusiteAskFitLog.querySnapshot(inProgress: nil, restEndsAt: nil)
        #expect(
            AndalusiteAskFitLog.nextExerciseWarmupSetsLoggedDialog(snapshot: missing)
                == AndalusiteAskFitLog.noInProgressDialog
        )
    }

    @Test func noExerciseInFocusStaysQuietEvenWhenLaterRowsHaveWarmupRest() {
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
                    []
                ),
                (
                    "Incline Press",
                    inclineId,
                    4,
                    "10",
                    90,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 95,
                            reps: 10,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .warmup
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = AndalusiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == nil)
        #expect(snapshot.nextExerciseName == nil)
        #expect(snapshot.canUseLastWarmupRest == false)
        #expect(
            AndalusiteAskFitLog.useNextExerciseLastWarmupRestDialog(snapshot: snapshot, now: now)
                == AndalusiteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            AndalusiteAskFitLog.nextExerciseLastWarmupRestDialog(snapshot: snapshot)
                == AndalusiteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            AndalusiteAskFitLog.nextExerciseWarmupSetsLoggedDialog(snapshot: snapshot)
                == AndalusiteAskFitLog.noExerciseInFocusDialog
        )
    }

    @Test func lastFocusedExerciseHasNoNext() {
        let inclineId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [inclineId],
            exercises: [
                (
                    "Incline Press",
                    inclineId,
                    4,
                    "10",
                    90,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 95,
                            reps: 10,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .warmup
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = AndalusiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.nextExerciseName == nil)
        #expect(snapshot.canUseLastWarmupRest == false)
        #expect(
            AndalusiteAskFitLog.useNextExerciseLastWarmupRestDialog(snapshot: snapshot, now: now)
                == AndalusiteAskFitLog.noNextExerciseDialog
        )
        #expect(
            AndalusiteAskFitLog.nextExerciseLastWarmupRestDialog(snapshot: snapshot)
                == AndalusiteAskFitLog.noNextExerciseDialog
        )
        #expect(
            AndalusiteAskFitLog.nextExerciseWarmupSetsLoggedDialog(snapshot: snapshot)
                == AndalusiteAskFitLog.noNextExerciseDialog
        )
    }

    @Test func openSlotAsNextDoesNotSkipToTwoAhead() {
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
                    loggedSets: []
                ),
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
                )
            ],
            activeExerciseIds: [benchId]
        )
        let now = Date()
        let snapshot = AndalusiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.focusedExerciseName == "Bench Press")
        #expect(snapshot.nextIsPlaceholder)
        #expect(snapshot.lastWarmupRestSeconds == nil)
        #expect(snapshot.canUseLastWarmupRest == false)
        #expect(
            AndalusiteAskFitLog.nextExerciseLastWarmupRestDialog(snapshot: snapshot)
                == "Push A still has an open slot."
        )
        #expect(
            AndalusiteAskFitLog.useNextExerciseLastWarmupRestDialog(snapshot: snapshot, now: now)
                == "Push A still has an open slot."
        )
    }

    @Test func nextWarmupRestStillAppliesWhenNextIsIncomplete() {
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
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 95,
                            reps: 10,
                            restTime: 45,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .warmup
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 115,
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
        let snapshot = AndalusiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.isReadyToFinish == false)
        #expect(snapshot.canUseLastWarmupRest)
        #expect(snapshot.warmupSetsLogged == 2)
        #expect(
            AndalusiteAskFitLog.nextExerciseWarmupSetsLoggedDialog(snapshot: snapshot)
                == "2 warmup sets logged on Incline Press."
        )
        #expect(
            AndalusiteAskFitLog.useNextExerciseLastWarmupRestDialog(snapshot: snapshot, now: now)
                == "Rest now 45 seconds."
        )
    }

    @Test func andalusiteSessionSnapshotRoundTripsThroughIntentBridge() {
        let original = FitLogIntentBridge.AndalusiteSessionSnapshot(
            inProgressWorkoutName: "Push A",
            focusedExerciseName: "Bench Press",
            focusedIsIncomplete: true,
            focusedIsPlaceholder: false,
            nextExerciseName: "Incline Press",
            nextIsIncomplete: false,
            nextIsPlaceholder: false,
            lastWarmupRestSeconds: 50,
            lastWarmupRestExerciseName: "Incline Press",
            warmupSetsLogged: 2,
            canUseLastWarmupRest: true,
            restEndsAtEpoch: 1_700_000_090,
            hasOpenPlaceholder: false,
            isReadyToFinish: false
        )
        FitLogIntentBridge.publishAndalusiteSessionSnapshot(original)
        let loaded = FitLogIntentBridge.loadAndalusiteSessionSnapshot()
        #expect(loaded == original)

        let restEnds = Date(timeIntervalSince1970: Date().timeIntervalSince1970 + 45)
        FitLogIntentBridge.publishAndalusiteRestEndsAt(restEnds)
        let loadedRest = FitLogIntentBridge.loadAndalusiteRestEndsAt()
        #expect(loadedRest != nil)
        #expect(AndalusiteAskFitLog.remainingRestSeconds(restEndsAt: loadedRest) != nil)

        FitLogIntentBridge.publishAndalusiteRestEndsAt(Date().addingTimeInterval(-5))
        #expect(FitLogIntentBridge.loadAndalusiteRestEndsAt() == nil)

        FitLogIntentBridge.queueUseNextExerciseLastWarmupRestTime()
        #expect(FitLogIntentBridge.consumePendingUseNextExerciseLastWarmupRestTime())
        #expect(FitLogIntentBridge.consumePendingUseNextExerciseLastWarmupRestTime() == false)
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

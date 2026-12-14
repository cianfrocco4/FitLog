//
//  ScheeliteAskFitLogTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct ScheeliteAskFitLogTests {

    @Test func previousLastTimedRestIgnoresFocusedAndSkipsWarmupAndWorkingOnPrevious() {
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
                            weight: 185,
                            reps: 8,
                            restTime: 180,
                            timestamp: Date().addingTimeInterval(-60),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 90,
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
                            weight: 135,
                            reps: 10,
                            restTime: 50,
                            timestamp: Date(),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ScheeliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Push A")
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.previousExerciseName == "Bench Press")
        #expect(snapshot.lastTimedRestSeconds == 180)
        #expect(snapshot.lastTimedRestExerciseName == "Bench Press")
        #expect(snapshot.timedSetsLogged == 1)
        #expect(snapshot.canUseLastTimedRest)
        #expect(ScheeliteAskFitLog.lastTimedRestTargetSeconds(snapshot: snapshot) == 180)
        #expect(
            ScheeliteAskFitLog.usePreviousExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Rest now 3 minutes."
        )
        #expect(
            ScheeliteAskFitLog.previousExerciseLastTimedRestDialog(snapshot: snapshot)
                == "Last timed rest previous exercise was 3 minutes on Bench Press."
        )
        #expect(
            ScheeliteAskFitLog.previousExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == "1 timed set logged on Bench Press."
        )
    }

    @Test func previousWorkingOnlyDoesNotBorrowLastTimedRestFromFocusedOrTwoBack() {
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
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 30, reps: 12)]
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
                            weight: 135,
                            reps: 10,
                            restTime: 75,
                            timestamp: Date(),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ScheeliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.previousExerciseName == "Bench Press")
        #expect(snapshot.lastTimedRestSeconds == nil)
        #expect(snapshot.timedSetsLogged == 0)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            ScheeliteAskFitLog.usePreviousExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == ScheeliteAskFitLog.noTimedRestDialog
        )
        #expect(
            ScheeliteAskFitLog.previousExerciseLastTimedRestDialog(snapshot: snapshot)
                == ScheeliteAskFitLog.noTimedRestDialog
        )
        #expect(
            ScheeliteAskFitLog.previousExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == ScheeliteAskFitLog.noTimedSetsDialog
        )
    }

    @Test func laterTimedRestOnPreviousRowBeatsEarlierOnSameRow() {
        let benchId = UUID()
        let inclineId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [inclineId],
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
                            restTime: 60,
                            timestamp: Date().addingTimeInterval(-30),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 175,
                            reps: 8,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 145, reps: 8)]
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
        let snapshot = ScheeliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastTimedRestSeconds == 90)
        #expect(snapshot.timedSetsLogged == 2)
        #expect(
            ScheeliteAskFitLog.previousExerciseLastTimedRestDialog(snapshot: snapshot)
                == "Last timed rest previous exercise was 1 minute, 30 seconds on Bench Press."
        )
        #expect(
            ScheeliteAskFitLog.previousExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == "2 timed sets logged on Bench Press."
        )
    }

    @Test func dropSegmentsOnWorkingTypedSetDoNotCountAsTimedOnPrevious() {
        let benchId = UUID()
        let inclineId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [inclineId],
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
                            restTime: 55,
                            timestamp: Date().addingTimeInterval(-30),
                            setType: .working,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 70,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 12,
                            restTime: 80,
                            timestamp: Date().addingTimeInterval(-10),
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 145, reps: 8)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 0,
                            reps: 30,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .amrap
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
        let snapshot = ScheeliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastTimedRestSeconds == nil)
        #expect(snapshot.timedSetsLogged == 0)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            ScheeliteAskFitLog.previousExerciseLastTimedRestDialog(snapshot: snapshot)
                == ScheeliteAskFitLog.noTimedRestDialog
        )
        #expect(
            ScheeliteAskFitLog.previousExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == ScheeliteAskFitLog.noTimedSetsDialog
        )
    }

    @Test func previousCardioDoesNotInventTimedRestOrTimedSets() {
        let zone2Id = UUID()
        let inclineId = UUID()
        let live = session(
            name: "Hybrid",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [inclineId],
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
                            timestamp: Date(),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 0, reps: 8)],
                            cardioMetrics: CardioMetrics(durationSec: 45 * 60)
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
        let snapshot = ScheeliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.previousExerciseName == "Zone 2")
        #expect(snapshot.lastTimedRestSeconds == nil)
        #expect(snapshot.timedSetsLogged == 0)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            ScheeliteAskFitLog.usePreviousExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == ScheeliteAskFitLog.noTimedRestDialog
        )
        #expect(
            ScheeliteAskFitLog.previousExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == ScheeliteAskFitLog.noTimedSetsDialog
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
            exercises: [
                (
                    "Bench Press",
                    benchId,
                    4,
                    "8",
                    150,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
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
        let idle = ScheeliteAskFitLog.querySnapshot(inProgress: live, restEndsAt: nil, now: now)
        #expect(idle.canUseLastTimedRest == false)
        #expect(
            ScheeliteAskFitLog.usePreviousExerciseLastTimedRestDialog(snapshot: idle, now: now)
                == ScheeliteAskFitLog.noRestTimerDialog
        )
        #expect(
            ScheeliteAskFitLog.previousExerciseLastTimedRestDialog(snapshot: idle)
                == "Last timed rest previous exercise was 1 minute, 30 seconds on Bench Press."
        )
        #expect(
            ScheeliteAskFitLog.previousExerciseTimedSetsLoggedDialog(snapshot: idle)
                == "1 timed set logged on Bench Press."
        )

        let expired = ScheeliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(-5),
            now: now
        )
        #expect(expired.canUseLastTimedRest == false)
        #expect(
            ScheeliteAskFitLog.usePreviousExerciseLastTimedRestDialog(snapshot: expired, now: now)
                == ScheeliteAskFitLog.noRestTimerDialog
        )
    }

    @Test func remainingOneSecondCanUsePreviousLastTimedRestWithoutStartingRest() {
        let benchId = UUID()
        let inclineId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [inclineId],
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
                            restTime: 210,
                            timestamp: Date(),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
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
        let snapshot = ScheeliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(1),
            now: now
        )
        #expect(snapshot.canUseLastTimedRest)
        #expect(ScheeliteAskFitLog.lastTimedRestTargetSeconds(snapshot: snapshot) == 210)
        #expect(
            ScheeliteAskFitLog.usePreviousExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Rest now 3 minutes, 30 seconds."
        )
    }

    @Test func timedRestAboveCapStopsAtTenMinutesAndDoesNotSkip() {
        let benchId = UUID()
        let inclineId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [inclineId],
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
                            restTime: 900,
                            timestamp: Date(),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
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
        let snapshot = ScheeliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastTimedRestSeconds == 900)
        #expect(ScheeliteAskFitLog.lastTimedRestTargetSeconds(snapshot: snapshot) == 600)
        #expect(
            ScheeliteAskFitLog.usePreviousExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Rest now 10 minutes."
        )
        #expect(snapshot.canUseLastTimedRest)
    }

    @Test func zeroTimedRestSkipsThatSetForRestButStillCountsTheSet() {
        let benchId = UUID()
        let inclineId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [inclineId],
            exercises: [
                (
                    "Bench Press",
                    benchId,
                    4,
                    "8",
                    150,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 60,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 175,
                            reps: 8,
                            restTime: 0,
                            timestamp: Date(),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 145, reps: 8)]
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
        let snapshot = ScheeliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastTimedRestSeconds == 60)
        #expect(snapshot.timedSetsLogged == 2)
        #expect(ScheeliteAskFitLog.lastTimedRestTargetSeconds(snapshot: snapshot) == 60)
        #expect(
            ScheeliteAskFitLog.usePreviousExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute."
        )
        #expect(
            ScheeliteAskFitLog.previousExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == "2 timed sets logged on Bench Press."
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
                            weight: 185,
                            reps: 8,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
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
                    []
                )
            ]
        )
        let now = Date()
        let finishedSnapshot = ScheeliteAskFitLog.querySnapshot(
            inProgress: finished,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(finishedSnapshot.inProgressWorkoutName == nil)
        #expect(finishedSnapshot.canUseLastTimedRest == false)
        #expect(
            ScheeliteAskFitLog.usePreviousExerciseLastTimedRestDialog(snapshot: finishedSnapshot, now: now)
                == ScheeliteAskFitLog.noInProgressDialog
        )
        #expect(
            ScheeliteAskFitLog.previousExerciseLastTimedRestDialog(snapshot: finishedSnapshot)
                == ScheeliteAskFitLog.noInProgressDialog
        )
        #expect(
            ScheeliteAskFitLog.previousExerciseTimedSetsLoggedDialog(snapshot: finishedSnapshot)
                == ScheeliteAskFitLog.noInProgressDialog
        )

        let missing = ScheeliteAskFitLog.querySnapshot(inProgress: nil, restEndsAt: nil)
        #expect(
            ScheeliteAskFitLog.previousExerciseTimedSetsLoggedDialog(snapshot: missing)
                == ScheeliteAskFitLog.noInProgressDialog
        )
    }

    @Test func noExerciseInFocusStaysQuietEvenWhenEarlierRowsHaveTimedRest() {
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
                            weight: 185,
                            reps: 8,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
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
        let snapshot = ScheeliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == nil)
        #expect(snapshot.previousExerciseName == nil)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            ScheeliteAskFitLog.usePreviousExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == ScheeliteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            ScheeliteAskFitLog.previousExerciseLastTimedRestDialog(snapshot: snapshot)
                == ScheeliteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            ScheeliteAskFitLog.previousExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == ScheeliteAskFitLog.noExerciseInFocusDialog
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
                            weight: 185,
                            reps: 8,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ScheeliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Bench Press")
        #expect(snapshot.previousExerciseName == nil)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            ScheeliteAskFitLog.usePreviousExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == ScheeliteAskFitLog.noPreviousExerciseDialog
        )
        #expect(
            ScheeliteAskFitLog.previousExerciseLastTimedRestDialog(snapshot: snapshot)
                == ScheeliteAskFitLog.noPreviousExerciseDialog
        )
        #expect(
            ScheeliteAskFitLog.previousExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == ScheeliteAskFitLog.noPreviousExerciseDialog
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
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 30, reps: 12)]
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
        let snapshot = ScheeliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.previousIsPlaceholder)
        #expect(snapshot.lastTimedRestSeconds == nil)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            ScheeliteAskFitLog.previousExerciseLastTimedRestDialog(snapshot: snapshot)
                == "Push A still has an open slot."
        )
        #expect(
            ScheeliteAskFitLog.usePreviousExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Push A still has an open slot."
        )
    }

    @Test func warmupWorkingAndFailureOnlyOnPreviousDoNotInventTimedRest() {
        let benchId = UUID()
        let inclineId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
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
                            restTime: 45,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .warmup
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 50,
                            timestamp: Date().addingTimeInterval(-10),
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 60,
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
        let snapshot = ScheeliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastTimedRestSeconds == nil)
        #expect(snapshot.timedSetsLogged == 0)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            ScheeliteAskFitLog.previousExerciseLastTimedRestDialog(snapshot: snapshot)
                == ScheeliteAskFitLog.noTimedRestDialog
        )
        #expect(
            ScheeliteAskFitLog.usePreviousExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == ScheeliteAskFitLog.noTimedRestDialog
        )
        #expect(
            ScheeliteAskFitLog.previousExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == ScheeliteAskFitLog.noTimedSetsDialog
        )
    }

    @Test func previousTimedRestStillAppliesWhenFocusedIsIncomplete() {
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
                            weight: 185,
                            reps: 8,
                            restTime: 45,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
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
        let snapshot = ScheeliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.isReadyToFinish == false)
        #expect(snapshot.canUseLastTimedRest)
        #expect(snapshot.timedSetsLogged == 1)
        #expect(
            ScheeliteAskFitLog.previousExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == "1 timed set logged on Bench Press."
        )
        #expect(
            ScheeliteAskFitLog.usePreviousExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Rest now 45 seconds."
        )
    }

    @Test func scheeliteSessionSnapshotRoundTripsThroughIntentBridge() {
        let original = FitLogIntentBridge.ScheeliteSessionSnapshot(
            inProgressWorkoutName: "Push A",
            focusedExerciseName: "Incline Press",
            focusedIsIncomplete: true,
            focusedIsPlaceholder: false,
            previousExerciseName: "Bench Press",
            previousIsIncomplete: false,
            previousIsPlaceholder: false,
            lastTimedRestSeconds: 40,
            lastTimedRestExerciseName: "Bench Press",
            timedSetsLogged: 2,
            canUseLastTimedRest: true,
            restEndsAtEpoch: 1_700_000_090,
            hasOpenPlaceholder: false,
            isReadyToFinish: false
        )
        FitLogIntentBridge.publishScheeliteSessionSnapshot(original)
        let loaded = FitLogIntentBridge.loadScheeliteSessionSnapshot()
        #expect(loaded == original)

        let restEnds = Date(timeIntervalSince1970: Date().timeIntervalSince1970 + 45)
        FitLogIntentBridge.publishScheeliteRestEndsAt(restEnds)
        let loadedRest = FitLogIntentBridge.loadScheeliteRestEndsAt()
        #expect(loadedRest != nil)
        #expect(ScheeliteAskFitLog.remainingRestSeconds(restEndsAt: loadedRest) != nil)

        FitLogIntentBridge.publishScheeliteRestEndsAt(Date().addingTimeInterval(-5))
        #expect(FitLogIntentBridge.loadScheeliteRestEndsAt() == nil)

        FitLogIntentBridge.queueUsePreviousExerciseLastTimedRestTime()
        #expect(FitLogIntentBridge.consumePendingUsePreviousExerciseLastTimedRestTime())
        #expect(FitLogIntentBridge.consumePendingUsePreviousExerciseLastTimedRestTime() == false)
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

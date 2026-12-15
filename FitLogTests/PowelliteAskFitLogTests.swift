//
//  PowelliteAskFitLogTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct PowelliteAskFitLogTests {

    @Test func nextLastTimedRestIgnoresFocusedAndSkipsWarmupAndWorkingOnNext() {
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
                            weight: 185,
                            reps: 8,
                            restTime: 50,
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
                    120,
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
                            weight: 135,
                            reps: 10,
                            restTime: 180,
                            timestamp: Date().addingTimeInterval(-60),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 10,
                            restTime: 90,
                            timestamp: Date().addingTimeInterval(-30),
                            setType: .working
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = PowelliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Push A")
        #expect(snapshot.focusedExerciseName == "Bench Press")
        #expect(snapshot.nextExerciseName == "Incline Press")
        #expect(snapshot.lastTimedRestSeconds == 180)
        #expect(snapshot.lastTimedRestExerciseName == "Incline Press")
        #expect(snapshot.timedSetsLogged == 1)
        #expect(snapshot.canUseLastTimedRest)
        #expect(PowelliteAskFitLog.lastTimedRestTargetSeconds(snapshot: snapshot) == 180)
        #expect(
            PowelliteAskFitLog.useNextExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Rest now 3 minutes."
        )
        #expect(
            PowelliteAskFitLog.nextExerciseLastTimedRestDialog(snapshot: snapshot)
                == "Last timed rest next exercise was 3 minutes on Incline Press."
        )
        #expect(
            PowelliteAskFitLog.nextExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == "1 timed set logged on Incline Press."
        )
    }

    @Test func nextWorkingOnlyDoesNotBorrowLastTimedRestFromFocusedOrTwoAhead() {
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
                            weight: 185,
                            reps: 8,
                            restTime: 75,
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
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 30, reps: 12)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = PowelliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Bench Press")
        #expect(snapshot.nextExerciseName == "Incline Press")
        #expect(snapshot.lastTimedRestSeconds == nil)
        #expect(snapshot.timedSetsLogged == 0)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            PowelliteAskFitLog.useNextExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == PowelliteAskFitLog.noTimedRestDialog
        )
        #expect(
            PowelliteAskFitLog.nextExerciseLastTimedRestDialog(snapshot: snapshot)
                == PowelliteAskFitLog.noTimedRestDialog
        )
        #expect(
            PowelliteAskFitLog.nextExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == PowelliteAskFitLog.noTimedSetsDialog
        )
    }

    @Test func laterTimedRestOnNextRowBeatsEarlierOnSameRow() {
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
                    150,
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
                            weight: 135,
                            reps: 10,
                            restTime: 60,
                            timestamp: Date().addingTimeInterval(-30),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 125,
                            reps: 10,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 105, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = PowelliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastTimedRestSeconds == 90)
        #expect(snapshot.timedSetsLogged == 2)
        #expect(
            PowelliteAskFitLog.nextExerciseLastTimedRestDialog(snapshot: snapshot)
                == "Last timed rest next exercise was 1 minute, 30 seconds on Incline Press."
        )
        #expect(
            PowelliteAskFitLog.nextExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == "2 timed sets logged on Incline Press."
        )
    }

    @Test func dropSegmentsOnWorkingTypedSetDoNotCountAsTimedOnNext() {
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
                            weight: 135,
                            reps: 10,
                            restTime: 55,
                            timestamp: Date().addingTimeInterval(-30),
                            setType: .working,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 10,
                            restTime: 70,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 12,
                            restTime: 80,
                            timestamp: Date().addingTimeInterval(-10),
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 105, reps: 10)]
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
                )
            ]
        )
        let now = Date()
        let snapshot = PowelliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastTimedRestSeconds == nil)
        #expect(snapshot.timedSetsLogged == 0)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            PowelliteAskFitLog.nextExerciseLastTimedRestDialog(snapshot: snapshot)
                == PowelliteAskFitLog.noTimedRestDialog
        )
        #expect(
            PowelliteAskFitLog.nextExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == PowelliteAskFitLog.noTimedSetsDialog
        )
    }

    @Test func nextCardioDoesNotInventTimedRestOrTimedSets() {
        let inclineId = UUID()
        let zone2Id = UUID()
        let live = session(
            name: "Hybrid",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [inclineId],
            completedExerciseIds: [],
            exercises: [
                (
                    "Incline Press",
                    inclineId,
                    4,
                    "10",
                    90,
                    nil,
                    []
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
                            dropSegments: [DropSetSegment(weight: 0, reps: 8)],
                            cardioMetrics: CardioMetrics(durationSec: 45 * 60)
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = PowelliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.nextExerciseName == "Zone 2")
        #expect(snapshot.lastTimedRestSeconds == nil)
        #expect(snapshot.timedSetsLogged == 0)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            PowelliteAskFitLog.useNextExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == PowelliteAskFitLog.noTimedRestDialog
        )
        #expect(
            PowelliteAskFitLog.nextExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == PowelliteAskFitLog.noTimedSetsDialog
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
            exercises: [
                (
                    "Bench Press",
                    benchId,
                    4,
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
                            weight: 135,
                            reps: 10,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let idle = PowelliteAskFitLog.querySnapshot(inProgress: live, restEndsAt: nil, now: now)
        #expect(idle.canUseLastTimedRest == false)
        #expect(
            PowelliteAskFitLog.useNextExerciseLastTimedRestDialog(snapshot: idle, now: now)
                == PowelliteAskFitLog.noRestTimerDialog
        )
        #expect(
            PowelliteAskFitLog.nextExerciseLastTimedRestDialog(snapshot: idle)
                == "Last timed rest next exercise was 1 minute, 30 seconds on Incline Press."
        )
        #expect(
            PowelliteAskFitLog.nextExerciseTimedSetsLoggedDialog(snapshot: idle)
                == "1 timed set logged on Incline Press."
        )

        let expired = PowelliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(-5),
            now: now
        )
        #expect(expired.canUseLastTimedRest == false)
        #expect(
            PowelliteAskFitLog.useNextExerciseLastTimedRestDialog(snapshot: expired, now: now)
                == PowelliteAskFitLog.noRestTimerDialog
        )
    }

    @Test func remainingOneSecondCanUseNextLastTimedRestWithoutStartingRest() {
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
                            weight: 135,
                            reps: 10,
                            restTime: 210,
                            timestamp: Date(),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = PowelliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(1),
            now: now
        )
        #expect(snapshot.canUseLastTimedRest)
        #expect(PowelliteAskFitLog.lastTimedRestTargetSeconds(snapshot: snapshot) == 210)
        #expect(
            PowelliteAskFitLog.useNextExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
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
            activeExerciseIds: [benchId],
            exercises: [
                (
                    "Bench Press",
                    benchId,
                    4,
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
                            weight: 135,
                            reps: 10,
                            restTime: 900,
                            timestamp: Date(),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = PowelliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastTimedRestSeconds == 900)
        #expect(PowelliteAskFitLog.lastTimedRestTargetSeconds(snapshot: snapshot) == 600)
        #expect(
            PowelliteAskFitLog.useNextExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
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
            activeExerciseIds: [benchId],
            exercises: [
                (
                    "Bench Press",
                    benchId,
                    4,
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
                            weight: 135,
                            reps: 10,
                            restTime: 60,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 125,
                            reps: 10,
                            restTime: 0,
                            timestamp: Date(),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 105, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = PowelliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastTimedRestSeconds == 60)
        #expect(snapshot.timedSetsLogged == 2)
        #expect(PowelliteAskFitLog.lastTimedRestTargetSeconds(snapshot: snapshot) == 60)
        #expect(
            PowelliteAskFitLog.useNextExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute."
        )
        #expect(
            PowelliteAskFitLog.nextExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == "2 timed sets logged on Incline Press."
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
                    []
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
                            weight: 135,
                            reps: 8,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 115, reps: 8)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let finishedSnapshot = PowelliteAskFitLog.querySnapshot(
            inProgress: finished,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(finishedSnapshot.inProgressWorkoutName == nil)
        #expect(finishedSnapshot.canUseLastTimedRest == false)
        #expect(
            PowelliteAskFitLog.useNextExerciseLastTimedRestDialog(snapshot: finishedSnapshot, now: now)
                == PowelliteAskFitLog.noInProgressDialog
        )
        #expect(
            PowelliteAskFitLog.nextExerciseLastTimedRestDialog(snapshot: finishedSnapshot)
                == PowelliteAskFitLog.noInProgressDialog
        )
        #expect(
            PowelliteAskFitLog.nextExerciseTimedSetsLoggedDialog(snapshot: finishedSnapshot)
                == PowelliteAskFitLog.noInProgressDialog
        )

        let missing = PowelliteAskFitLog.querySnapshot(inProgress: nil, restEndsAt: nil)
        #expect(
            PowelliteAskFitLog.nextExerciseTimedSetsLoggedDialog(snapshot: missing)
                == PowelliteAskFitLog.noInProgressDialog
        )
    }

    @Test func noExerciseInFocusStaysQuietEvenWhenLaterRowsHaveTimedRest() {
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
                            weight: 135,
                            reps: 10,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = PowelliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == nil)
        #expect(snapshot.nextExerciseName == nil)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            PowelliteAskFitLog.useNextExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == PowelliteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            PowelliteAskFitLog.nextExerciseLastTimedRestDialog(snapshot: snapshot)
                == PowelliteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            PowelliteAskFitLog.nextExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == PowelliteAskFitLog.noExerciseInFocusDialog
        )
    }

    @Test func lastFocusedExerciseHasNoNext() {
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
        let snapshot = PowelliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Bench Press")
        #expect(snapshot.nextExerciseName == nil)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            PowelliteAskFitLog.useNextExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == PowelliteAskFitLog.noNextExerciseDialog
        )
        #expect(
            PowelliteAskFitLog.nextExerciseLastTimedRestDialog(snapshot: snapshot)
                == PowelliteAskFitLog.noNextExerciseDialog
        )
        #expect(
            PowelliteAskFitLog.nextExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == PowelliteAskFitLog.noNextExerciseDialog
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
                    loggedSets: []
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
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 30, reps: 12)]
                        )
                    ]
                )
            ],
            activeExerciseIds: [benchId]
        )
        let now = Date()
        let snapshot = PowelliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.focusedExerciseName == "Bench Press")
        #expect(snapshot.nextIsPlaceholder)
        #expect(snapshot.lastTimedRestSeconds == nil)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            PowelliteAskFitLog.nextExerciseLastTimedRestDialog(snapshot: snapshot)
                == "Push A still has an open slot."
        )
        #expect(
            PowelliteAskFitLog.useNextExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Push A still has an open slot."
        )
    }

    @Test func warmupWorkingAndFailureOnlyOnNextDoNotInventTimedRest() {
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
                            reps: 8,
                            restTime: 45,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .warmup
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 10,
                            restTime: 50,
                            timestamp: Date().addingTimeInterval(-10),
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 10,
                            restTime: 60,
                            timestamp: Date(),
                            setType: .working
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = PowelliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastTimedRestSeconds == nil)
        #expect(snapshot.timedSetsLogged == 0)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            PowelliteAskFitLog.nextExerciseLastTimedRestDialog(snapshot: snapshot)
                == PowelliteAskFitLog.noTimedRestDialog
        )
        #expect(
            PowelliteAskFitLog.useNextExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == PowelliteAskFitLog.noTimedRestDialog
        )
        #expect(
            PowelliteAskFitLog.nextExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == PowelliteAskFitLog.noTimedSetsDialog
        )
    }

    @Test func nextTimedRestStillAppliesWhenFocusedIsIncomplete() {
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
                            weight: 135,
                            reps: 10,
                            restTime: 45,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 10,
                            restTime: 75,
                            timestamp: Date(),
                            setType: .working
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = PowelliteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.isReadyToFinish == false)
        #expect(snapshot.canUseLastTimedRest)
        #expect(snapshot.timedSetsLogged == 1)
        #expect(
            PowelliteAskFitLog.nextExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == "1 timed set logged on Incline Press."
        )
        #expect(
            PowelliteAskFitLog.useNextExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Rest now 45 seconds."
        )
    }

    @Test func powelliteSessionSnapshotRoundTripsThroughIntentBridge() {
        let original = FitLogIntentBridge.PowelliteSessionSnapshot(
            inProgressWorkoutName: "Push A",
            focusedExerciseName: "Bench Press",
            focusedIsIncomplete: true,
            focusedIsPlaceholder: false,
            nextExerciseName: "Incline Press",
            nextIsIncomplete: false,
            nextIsPlaceholder: false,
            lastTimedRestSeconds: 40,
            lastTimedRestExerciseName: "Incline Press",
            timedSetsLogged: 2,
            canUseLastTimedRest: true,
            restEndsAtEpoch: 1_700_000_090,
            hasOpenPlaceholder: false,
            isReadyToFinish: false
        )
        FitLogIntentBridge.publishPowelliteSessionSnapshot(original)
        let loaded = FitLogIntentBridge.loadPowelliteSessionSnapshot()
        #expect(loaded == original)

        let restEnds = Date(timeIntervalSince1970: Date().timeIntervalSince1970 + 45)
        FitLogIntentBridge.publishPowelliteRestEndsAt(restEnds)
        let loadedRest = FitLogIntentBridge.loadPowelliteRestEndsAt()
        #expect(loadedRest != nil)
        #expect(PowelliteAskFitLog.remainingRestSeconds(restEndsAt: loadedRest) != nil)

        FitLogIntentBridge.publishPowelliteRestEndsAt(Date().addingTimeInterval(-5))
        #expect(FitLogIntentBridge.loadPowelliteRestEndsAt() == nil)

        FitLogIntentBridge.queueUseNextExerciseLastTimedRestTime()
        #expect(FitLogIntentBridge.consumePendingUseNextExerciseLastTimedRestTime())
        #expect(FitLogIntentBridge.consumePendingUseNextExerciseLastTimedRestTime() == false)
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

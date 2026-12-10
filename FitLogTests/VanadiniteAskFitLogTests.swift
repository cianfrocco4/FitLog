//
//  VanadiniteAskFitLogTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct VanadiniteAskFitLogTests {

    @Test func previousLastAmrapRestIgnoresFocusedAndSkipsWarmupAndWorkingOnPrevious() {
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
                            setType: .amrap,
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
                            setType: .amrap,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = VanadiniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Push A")
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.previousExerciseName == "Bench Press")
        #expect(snapshot.lastAmrapRestSeconds == 180)
        #expect(snapshot.lastAmrapRestExerciseName == "Bench Press")
        #expect(snapshot.amrapSetsLogged == 1)
        #expect(snapshot.canUseLastAmrapRest)
        #expect(VanadiniteAskFitLog.lastAmrapRestTargetSeconds(snapshot: snapshot) == 180)
        #expect(
            VanadiniteAskFitLog.usePreviousExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Rest now 3 minutes."
        )
        #expect(
            VanadiniteAskFitLog.previousExerciseLastAmrapRestDialog(snapshot: snapshot)
                == "Last AMRAP rest previous exercise was 3 minutes on Bench Press."
        )
        #expect(
            VanadiniteAskFitLog.previousExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == "1 AMRAP set logged on Bench Press."
        )
    }

    @Test func previousWorkingOnlyDoesNotBorrowLastAmrapRestFromFocusedOrTwoBack() {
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
                            setType: .amrap,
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
                            setType: .amrap,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = VanadiniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.previousExerciseName == "Bench Press")
        #expect(snapshot.lastAmrapRestSeconds == nil)
        #expect(snapshot.amrapSetsLogged == 0)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            VanadiniteAskFitLog.usePreviousExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == VanadiniteAskFitLog.noAmrapRestDialog
        )
        #expect(
            VanadiniteAskFitLog.previousExerciseLastAmrapRestDialog(snapshot: snapshot)
                == VanadiniteAskFitLog.noAmrapRestDialog
        )
        #expect(
            VanadiniteAskFitLog.previousExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == VanadiniteAskFitLog.noAmrapSetsDialog
        )
    }

    @Test func laterAmrapRestOnPreviousRowBeatsEarlierOnSameRow() {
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
                            setType: .amrap,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 175,
                            reps: 8,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .amrap,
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
        let snapshot = VanadiniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastAmrapRestSeconds == 90)
        #expect(snapshot.amrapSetsLogged == 2)
        #expect(
            VanadiniteAskFitLog.previousExerciseLastAmrapRestDialog(snapshot: snapshot)
                == "Last AMRAP rest previous exercise was 1 minute, 30 seconds on Bench Press."
        )
        #expect(
            VanadiniteAskFitLog.previousExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == "2 AMRAP sets logged on Bench Press."
        )
    }

    @Test func dropSegmentsOnWorkingTypedSetDoNotCountAsAmrapOnPrevious() {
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
        let snapshot = VanadiniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastAmrapRestSeconds == nil)
        #expect(snapshot.amrapSetsLogged == 0)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            VanadiniteAskFitLog.previousExerciseLastAmrapRestDialog(snapshot: snapshot)
                == VanadiniteAskFitLog.noAmrapRestDialog
        )
        #expect(
            VanadiniteAskFitLog.previousExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == VanadiniteAskFitLog.noAmrapSetsDialog
        )
    }

    @Test func previousCardioDoesNotInventAmrapRestOrAmrapSets() {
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
                            setType: .amrap,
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
        let snapshot = VanadiniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.previousExerciseName == "Zone 2")
        #expect(snapshot.lastAmrapRestSeconds == nil)
        #expect(snapshot.amrapSetsLogged == 0)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            VanadiniteAskFitLog.usePreviousExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == VanadiniteAskFitLog.noAmrapRestDialog
        )
        #expect(
            VanadiniteAskFitLog.previousExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == VanadiniteAskFitLog.noAmrapSetsDialog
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
                            setType: .amrap,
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
        let idle = VanadiniteAskFitLog.querySnapshot(inProgress: live, restEndsAt: nil, now: now)
        #expect(idle.canUseLastAmrapRest == false)
        #expect(
            VanadiniteAskFitLog.usePreviousExerciseLastAmrapRestDialog(snapshot: idle, now: now)
                == VanadiniteAskFitLog.noRestTimerDialog
        )
        #expect(
            VanadiniteAskFitLog.previousExerciseLastAmrapRestDialog(snapshot: idle)
                == "Last AMRAP rest previous exercise was 1 minute, 30 seconds on Bench Press."
        )
        #expect(
            VanadiniteAskFitLog.previousExerciseAmrapSetsLoggedDialog(snapshot: idle)
                == "1 AMRAP set logged on Bench Press."
        )

        let expired = VanadiniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(-5),
            now: now
        )
        #expect(expired.canUseLastAmrapRest == false)
        #expect(
            VanadiniteAskFitLog.usePreviousExerciseLastAmrapRestDialog(snapshot: expired, now: now)
                == VanadiniteAskFitLog.noRestTimerDialog
        )
    }

    @Test func remainingOneSecondCanUsePreviousLastAmrapRestWithoutStartingRest() {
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
                            setType: .amrap,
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
        let snapshot = VanadiniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(1),
            now: now
        )
        #expect(snapshot.canUseLastAmrapRest)
        #expect(VanadiniteAskFitLog.lastAmrapRestTargetSeconds(snapshot: snapshot) == 210)
        #expect(
            VanadiniteAskFitLog.usePreviousExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Rest now 3 minutes, 30 seconds."
        )
    }

    @Test func amrapRestAboveCapStopsAtTenMinutesAndDoesNotSkip() {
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
                            setType: .amrap,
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
        let snapshot = VanadiniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastAmrapRestSeconds == 900)
        #expect(VanadiniteAskFitLog.lastAmrapRestTargetSeconds(snapshot: snapshot) == 600)
        #expect(
            VanadiniteAskFitLog.usePreviousExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Rest now 10 minutes."
        )
        #expect(snapshot.canUseLastAmrapRest)
    }

    @Test func zeroAmrapRestSkipsThatSetForRestButStillCountsTheSet() {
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
                            setType: .amrap,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 175,
                            reps: 8,
                            restTime: 0,
                            timestamp: Date(),
                            setType: .amrap,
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
        let snapshot = VanadiniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastAmrapRestSeconds == 60)
        #expect(snapshot.amrapSetsLogged == 2)
        #expect(VanadiniteAskFitLog.lastAmrapRestTargetSeconds(snapshot: snapshot) == 60)
        #expect(
            VanadiniteAskFitLog.usePreviousExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute."
        )
        #expect(
            VanadiniteAskFitLog.previousExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == "2 AMRAP sets logged on Bench Press."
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
                            setType: .amrap,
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
        let finishedSnapshot = VanadiniteAskFitLog.querySnapshot(
            inProgress: finished,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(finishedSnapshot.inProgressWorkoutName == nil)
        #expect(finishedSnapshot.canUseLastAmrapRest == false)
        #expect(
            VanadiniteAskFitLog.usePreviousExerciseLastAmrapRestDialog(snapshot: finishedSnapshot, now: now)
                == VanadiniteAskFitLog.noInProgressDialog
        )
        #expect(
            VanadiniteAskFitLog.previousExerciseLastAmrapRestDialog(snapshot: finishedSnapshot)
                == VanadiniteAskFitLog.noInProgressDialog
        )
        #expect(
            VanadiniteAskFitLog.previousExerciseAmrapSetsLoggedDialog(snapshot: finishedSnapshot)
                == VanadiniteAskFitLog.noInProgressDialog
        )

        let missing = VanadiniteAskFitLog.querySnapshot(inProgress: nil, restEndsAt: nil)
        #expect(
            VanadiniteAskFitLog.previousExerciseAmrapSetsLoggedDialog(snapshot: missing)
                == VanadiniteAskFitLog.noInProgressDialog
        )
    }

    @Test func noExerciseInFocusStaysQuietEvenWhenEarlierRowsHaveAmrapRest() {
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
                            setType: .amrap,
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
        let snapshot = VanadiniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == nil)
        #expect(snapshot.previousExerciseName == nil)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            VanadiniteAskFitLog.usePreviousExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == VanadiniteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            VanadiniteAskFitLog.previousExerciseLastAmrapRestDialog(snapshot: snapshot)
                == VanadiniteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            VanadiniteAskFitLog.previousExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == VanadiniteAskFitLog.noExerciseInFocusDialog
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
                            setType: .amrap,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = VanadiniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Bench Press")
        #expect(snapshot.previousExerciseName == nil)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            VanadiniteAskFitLog.usePreviousExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == VanadiniteAskFitLog.noPreviousExerciseDialog
        )
        #expect(
            VanadiniteAskFitLog.previousExerciseLastAmrapRestDialog(snapshot: snapshot)
                == VanadiniteAskFitLog.noPreviousExerciseDialog
        )
        #expect(
            VanadiniteAskFitLog.previousExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == VanadiniteAskFitLog.noPreviousExerciseDialog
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
                            setType: .amrap,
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
        let snapshot = VanadiniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.previousIsPlaceholder)
        #expect(snapshot.lastAmrapRestSeconds == nil)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            VanadiniteAskFitLog.previousExerciseLastAmrapRestDialog(snapshot: snapshot)
                == "Push A still has an open slot."
        )
        #expect(
            VanadiniteAskFitLog.usePreviousExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Push A still has an open slot."
        )
    }

    @Test func warmupWorkingAndFailureOnlyOnPreviousDoNotInventAmrapRest() {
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
        let snapshot = VanadiniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastAmrapRestSeconds == nil)
        #expect(snapshot.amrapSetsLogged == 0)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            VanadiniteAskFitLog.previousExerciseLastAmrapRestDialog(snapshot: snapshot)
                == VanadiniteAskFitLog.noAmrapRestDialog
        )
        #expect(
            VanadiniteAskFitLog.usePreviousExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == VanadiniteAskFitLog.noAmrapRestDialog
        )
        #expect(
            VanadiniteAskFitLog.previousExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == VanadiniteAskFitLog.noAmrapSetsDialog
        )
    }

    @Test func previousAmrapRestStillAppliesWhenFocusedIsIncomplete() {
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
                            setType: .amrap,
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
        let snapshot = VanadiniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.isReadyToFinish == false)
        #expect(snapshot.canUseLastAmrapRest)
        #expect(snapshot.amrapSetsLogged == 1)
        #expect(
            VanadiniteAskFitLog.previousExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == "1 AMRAP set logged on Bench Press."
        )
        #expect(
            VanadiniteAskFitLog.usePreviousExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Rest now 45 seconds."
        )
    }

    @Test func vanadiniteSessionSnapshotRoundTripsThroughIntentBridge() {
        let original = FitLogIntentBridge.VanadiniteSessionSnapshot(
            inProgressWorkoutName: "Push A",
            focusedExerciseName: "Incline Press",
            focusedIsIncomplete: true,
            focusedIsPlaceholder: false,
            previousExerciseName: "Bench Press",
            previousIsIncomplete: false,
            previousIsPlaceholder: false,
            lastAmrapRestSeconds: 40,
            lastAmrapRestExerciseName: "Bench Press",
            amrapSetsLogged: 2,
            canUseLastAmrapRest: true,
            restEndsAtEpoch: 1_700_000_090,
            hasOpenPlaceholder: false,
            isReadyToFinish: false
        )
        FitLogIntentBridge.publishVanadiniteSessionSnapshot(original)
        let loaded = FitLogIntentBridge.loadVanadiniteSessionSnapshot()
        #expect(loaded == original)

        let restEnds = Date(timeIntervalSince1970: Date().timeIntervalSince1970 + 45)
        FitLogIntentBridge.publishVanadiniteRestEndsAt(restEnds)
        let loadedRest = FitLogIntentBridge.loadVanadiniteRestEndsAt()
        #expect(loadedRest != nil)
        #expect(VanadiniteAskFitLog.remainingRestSeconds(restEndsAt: loadedRest) != nil)

        FitLogIntentBridge.publishVanadiniteRestEndsAt(Date().addingTimeInterval(-5))
        #expect(FitLogIntentBridge.loadVanadiniteRestEndsAt() == nil)

        FitLogIntentBridge.queueUsePreviousExerciseLastAmrapRestTime()
        #expect(FitLogIntentBridge.consumePendingUsePreviousExerciseLastAmrapRestTime())
        #expect(FitLogIntentBridge.consumePendingUsePreviousExerciseLastAmrapRestTime() == false)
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

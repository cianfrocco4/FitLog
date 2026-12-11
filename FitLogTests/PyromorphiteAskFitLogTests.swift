//
//  PyromorphiteAskFitLogTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct PyromorphiteAskFitLogTests {

    @Test func nextLastAmrapRestIgnoresFocusedAndSkipsWarmupAndWorkingOnNext() {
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
            ,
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
                )]
        )
        let now = Date()
        let snapshot = PyromorphiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Push A")
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.nextExerciseName == "Bench Press")
        #expect(snapshot.lastAmrapRestSeconds == 180)
        #expect(snapshot.lastAmrapRestExerciseName == "Bench Press")
        #expect(snapshot.amrapSetsLogged == 1)
        #expect(snapshot.canUseLastAmrapRest)
        #expect(PyromorphiteAskFitLog.lastAmrapRestTargetSeconds(snapshot: snapshot) == 180)
        #expect(
            PyromorphiteAskFitLog.useNextExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Rest now 3 minutes."
        )
        #expect(
            PyromorphiteAskFitLog.nextExerciseLastAmrapRestDialog(snapshot: snapshot)
                == "Last AMRAP rest next exercise was 3 minutes on Bench Press."
        )
        #expect(
            PyromorphiteAskFitLog.nextExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == "1 AMRAP set logged on Bench Press."
        )
    }

    @Test func nextWorkingOnlyDoesNotBorrowLastAmrapRestFromFocusedOrTwoForward() {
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
            ,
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
                )]
        )
        let now = Date()
        let snapshot = PyromorphiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.nextExerciseName == "Bench Press")
        #expect(snapshot.lastAmrapRestSeconds == nil)
        #expect(snapshot.amrapSetsLogged == 0)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            PyromorphiteAskFitLog.useNextExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == PyromorphiteAskFitLog.noAmrapRestDialog
        )
        #expect(
            PyromorphiteAskFitLog.nextExerciseLastAmrapRestDialog(snapshot: snapshot)
                == PyromorphiteAskFitLog.noAmrapRestDialog
        )
        #expect(
            PyromorphiteAskFitLog.nextExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == PyromorphiteAskFitLog.noAmrapSetsDialog
        )
    }

    @Test func laterAmrapRestOnNextRowBeatsEarlierOnSameRow() {
        let benchId = UUID()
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
                    150,
                    nil,
                    []
                )
            ,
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
                )]
        )
        let now = Date()
        let snapshot = PyromorphiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastAmrapRestSeconds == 90)
        #expect(snapshot.amrapSetsLogged == 2)
        #expect(
            PyromorphiteAskFitLog.nextExerciseLastAmrapRestDialog(snapshot: snapshot)
                == "Last AMRAP rest next exercise was 1 minute, 30 seconds on Bench Press."
        )
        #expect(
            PyromorphiteAskFitLog.nextExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == "2 AMRAP sets logged on Bench Press."
        )
    }

    @Test func dropSegmentsOnWorkingTypedSetDoNotCountAsAmrapOnNext() {
        let benchId = UUID()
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
                    []
                ),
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
                            setType: .failure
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
                )
            ]
        )
        let now = Date()
        let snapshot = PyromorphiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastAmrapRestSeconds == nil)
        #expect(snapshot.amrapSetsLogged == 0)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            PyromorphiteAskFitLog.nextExerciseLastAmrapRestDialog(snapshot: snapshot)
                == PyromorphiteAskFitLog.noAmrapRestDialog
        )
        #expect(
            PyromorphiteAskFitLog.nextExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == PyromorphiteAskFitLog.noAmrapSetsDialog
        )
    }

    @Test func nextCardioDoesNotInventAmrapRestOrAmrapSets() {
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
                    "Incline Press",
                    inclineId,
                    4,
                    "10",
                    90,
                    nil,
                    []
                )
            ,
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
                )]
        )
        let now = Date()
        let snapshot = PyromorphiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.nextExerciseName == "Zone 2")
        #expect(snapshot.lastAmrapRestSeconds == nil)
        #expect(snapshot.amrapSetsLogged == 0)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            PyromorphiteAskFitLog.useNextExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == PyromorphiteAskFitLog.noAmrapRestDialog
        )
        #expect(
            PyromorphiteAskFitLog.nextExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == PyromorphiteAskFitLog.noAmrapSetsDialog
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
                    "Incline Press",
                    inclineId,
                    4,
                    "10",
                    90,
                    nil,
                    []
                )
            ,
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
                )]
        )
        let now = Date()
        let idle = PyromorphiteAskFitLog.querySnapshot(inProgress: live, restEndsAt: nil, now: now)
        #expect(idle.canUseLastAmrapRest == false)
        #expect(
            PyromorphiteAskFitLog.useNextExerciseLastAmrapRestDialog(snapshot: idle, now: now)
                == PyromorphiteAskFitLog.noRestTimerDialog
        )
        #expect(
            PyromorphiteAskFitLog.nextExerciseLastAmrapRestDialog(snapshot: idle)
                == "Last AMRAP rest next exercise was 1 minute, 30 seconds on Bench Press."
        )
        #expect(
            PyromorphiteAskFitLog.nextExerciseAmrapSetsLoggedDialog(snapshot: idle)
                == "1 AMRAP set logged on Bench Press."
        )

        let expired = PyromorphiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(-5),
            now: now
        )
        #expect(expired.canUseLastAmrapRest == false)
        #expect(
            PyromorphiteAskFitLog.useNextExerciseLastAmrapRestDialog(snapshot: expired, now: now)
                == PyromorphiteAskFitLog.noRestTimerDialog
        )
    }

    @Test func remainingOneSecondCanUseNextLastAmrapRestWithoutStartingRest() {
        let benchId = UUID()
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
                    []
                )
            ,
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
                )]
        )
        let now = Date()
        let snapshot = PyromorphiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(1),
            now: now
        )
        #expect(snapshot.canUseLastAmrapRest)
        #expect(PyromorphiteAskFitLog.lastAmrapRestTargetSeconds(snapshot: snapshot) == 210)
        #expect(
            PyromorphiteAskFitLog.useNextExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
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
                    "Incline Press",
                    inclineId,
                    4,
                    "10",
                    90,
                    nil,
                    []
                )
            ,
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
                )]
        )
        let now = Date()
        let snapshot = PyromorphiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastAmrapRestSeconds == 900)
        #expect(PyromorphiteAskFitLog.lastAmrapRestTargetSeconds(snapshot: snapshot) == 600)
        #expect(
            PyromorphiteAskFitLog.useNextExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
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
                    "Incline Press",
                    inclineId,
                    4,
                    "10",
                    90,
                    nil,
                    []
                )
            ,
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
                )]
        )
        let now = Date()
        let snapshot = PyromorphiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastAmrapRestSeconds == 60)
        #expect(snapshot.amrapSetsLogged == 2)
        #expect(PyromorphiteAskFitLog.lastAmrapRestTargetSeconds(snapshot: snapshot) == 60)
        #expect(
            PyromorphiteAskFitLog.useNextExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute."
        )
        #expect(
            PyromorphiteAskFitLog.nextExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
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
                    "Incline Press",
                    inclineId,
                    3,
                    "8",
                    90,
                    nil,
                    []
                )
            ,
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
                )]
        )
        let now = Date()
        let finishedSnapshot = PyromorphiteAskFitLog.querySnapshot(
            inProgress: finished,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(finishedSnapshot.inProgressWorkoutName == nil)
        #expect(finishedSnapshot.canUseLastAmrapRest == false)
        #expect(
            PyromorphiteAskFitLog.useNextExerciseLastAmrapRestDialog(snapshot: finishedSnapshot, now: now)
                == PyromorphiteAskFitLog.noInProgressDialog
        )
        #expect(
            PyromorphiteAskFitLog.nextExerciseLastAmrapRestDialog(snapshot: finishedSnapshot)
                == PyromorphiteAskFitLog.noInProgressDialog
        )
        #expect(
            PyromorphiteAskFitLog.nextExerciseAmrapSetsLoggedDialog(snapshot: finishedSnapshot)
                == PyromorphiteAskFitLog.noInProgressDialog
        )

        let missing = PyromorphiteAskFitLog.querySnapshot(inProgress: nil, restEndsAt: nil)
        #expect(
            PyromorphiteAskFitLog.nextExerciseAmrapSetsLoggedDialog(snapshot: missing)
                == PyromorphiteAskFitLog.noInProgressDialog
        )
    }

    @Test func noExerciseInFocusStaysQuietEvenWhenLaterRowsHaveAmrapRest() {
        let benchId = UUID()
        let inclineId = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [],
            exercises: [
                (
                    "Incline Press",
                    inclineId,
                    4,
                    "10",
                    90,
                    nil,
                    []
                )
            ,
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
                )]
        )
        let now = Date()
        let snapshot = PyromorphiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == nil)
        #expect(snapshot.nextExerciseName == nil)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            PyromorphiteAskFitLog.useNextExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == PyromorphiteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            PyromorphiteAskFitLog.nextExerciseLastAmrapRestDialog(snapshot: snapshot)
                == PyromorphiteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            PyromorphiteAskFitLog.nextExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == PyromorphiteAskFitLog.noExerciseInFocusDialog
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
                            setType: .amrap,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = PyromorphiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Bench Press")
        #expect(snapshot.nextExerciseName == nil)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            PyromorphiteAskFitLog.useNextExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == PyromorphiteAskFitLog.noNextExerciseDialog
        )
        #expect(
            PyromorphiteAskFitLog.nextExerciseLastAmrapRestDialog(snapshot: snapshot)
                == PyromorphiteAskFitLog.noNextExerciseDialog
        )
        #expect(
            PyromorphiteAskFitLog.nextExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == PyromorphiteAskFitLog.noNextExerciseDialog
        )
    }

    @Test func openSlotAsNextDoesNotSkipToTwoForward() {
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
            workout: Workout(id: UUID(), name: "Push A", exercises: [ incline, openSlot,fly]),
            startTime: Date().addingTimeInterval(-200),
            exerciseLogs: [
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: incline,
                    loggedSets: []
                )
            ,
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
                            setType: .amrap,
                            dropSegments: [DropSetSegment(weight: 30, reps: 12)]
                        )
                    ]
                )],
            activeExerciseIds: [inclineId]
        )
        let now = Date()
        let snapshot = PyromorphiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.nextIsPlaceholder)
        #expect(snapshot.lastAmrapRestSeconds == nil)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            PyromorphiteAskFitLog.nextExerciseLastAmrapRestDialog(snapshot: snapshot)
                == "Push A still has an open slot."
        )
        #expect(
            PyromorphiteAskFitLog.useNextExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Push A still has an open slot."
        )
    }

    @Test func warmupWorkingAndFailureOnlyOnNextDoNotInventAmrapRest() {
        let benchId = UUID()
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
                    []
                )
            ,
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
                )]
        )
        let now = Date()
        let snapshot = PyromorphiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastAmrapRestSeconds == nil)
        #expect(snapshot.amrapSetsLogged == 0)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            PyromorphiteAskFitLog.nextExerciseLastAmrapRestDialog(snapshot: snapshot)
                == PyromorphiteAskFitLog.noAmrapRestDialog
        )
        #expect(
            PyromorphiteAskFitLog.useNextExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == PyromorphiteAskFitLog.noAmrapRestDialog
        )
        #expect(
            PyromorphiteAskFitLog.nextExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == PyromorphiteAskFitLog.noAmrapSetsDialog
        )
    }

    @Test func nextAmrapRestStillAppliesWhenFocusedIsIncomplete() {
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
                    "Incline Press",
                    inclineId,
                    4,
                    "10",
                    90,
                    nil,
                    []
                )
            ,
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
                )]
        )
        let now = Date()
        let snapshot = PyromorphiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.isReadyToFinish == false)
        #expect(snapshot.canUseLastAmrapRest)
        #expect(snapshot.amrapSetsLogged == 1)
        #expect(
            PyromorphiteAskFitLog.nextExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == "1 AMRAP set logged on Bench Press."
        )
        #expect(
            PyromorphiteAskFitLog.useNextExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Rest now 45 seconds."
        )
    }

    @Test func pyromorphiteSessionSnapshotRoundTripsThroughIntentBridge() {
        let original = FitLogIntentBridge.PyromorphiteSessionSnapshot(
            inProgressWorkoutName: "Push A",
            focusedExerciseName: "Incline Press",
            focusedIsIncomplete: true,
            focusedIsPlaceholder: false,
            nextExerciseName: "Bench Press",
            nextIsIncomplete: false,
            nextIsPlaceholder: false,
            lastAmrapRestSeconds: 40,
            lastAmrapRestExerciseName: "Bench Press",
            amrapSetsLogged: 2,
            canUseLastAmrapRest: true,
            restEndsAtEpoch: 1_700_000_090,
            hasOpenPlaceholder: false,
            isReadyToFinish: false
        )
        FitLogIntentBridge.publishPyromorphiteSessionSnapshot(original)
        let loaded = FitLogIntentBridge.loadPyromorphiteSessionSnapshot()
        #expect(loaded == original)

        let restEnds = Date(timeIntervalSince1970: Date().timeIntervalSince1970 + 45)
        FitLogIntentBridge.publishPyromorphiteRestEndsAt(restEnds)
        let loadedRest = FitLogIntentBridge.loadPyromorphiteRestEndsAt()
        #expect(loadedRest != nil)
        #expect(PyromorphiteAskFitLog.remainingRestSeconds(restEndsAt: loadedRest) != nil)

        FitLogIntentBridge.publishPyromorphiteRestEndsAt(Date().addingTimeInterval(-5))
        #expect(FitLogIntentBridge.loadPyromorphiteRestEndsAt() == nil)

        FitLogIntentBridge.queueUseNextExerciseLastAmrapRestTime()
        #expect(FitLogIntentBridge.consumePendingUseNextExerciseLastAmrapRestTime())
        #expect(FitLogIntentBridge.consumePendingUseNextExerciseLastAmrapRestTime() == false)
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

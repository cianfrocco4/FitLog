//
//  AllaniteAskFitLogTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct AllaniteAskFitLogTests {

    @Test func nextLastDropSetRestIgnoresFocusedAndSkipsWarmupAndWorkingOnNext() {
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
                            setType: .dropSet,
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
                            setType: .dropSet,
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
        let snapshot = AllaniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Push A")
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.nextExerciseName == "Bench Press")
        #expect(snapshot.lastDropSetRestSeconds == 180)
        #expect(snapshot.lastDropSetRestExerciseName == "Bench Press")
        #expect(snapshot.dropSetsLogged == 1)
        #expect(snapshot.canUseLastDropSetRest)
        #expect(AllaniteAskFitLog.lastDropSetRestTargetSeconds(snapshot: snapshot) == 180)
        #expect(
            AllaniteAskFitLog.useNextExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Rest now 3 minutes."
        )
        #expect(
            AllaniteAskFitLog.nextExerciseLastDropSetRestDialog(snapshot: snapshot)
                == "Last drop set rest next exercise was 3 minutes on Bench Press."
        )
        #expect(
            AllaniteAskFitLog.nextExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == "1 drop set logged on Bench Press."
        )
    }

    @Test func nextWorkingOnlyDoesNotBorrowLastDropSetRestFromFocusedOrTwoForward() {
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
                            setType: .dropSet,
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
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 30, reps: 12)]
                        )
                    ]
                )]
        )
        let now = Date()
        let snapshot = AllaniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.nextExerciseName == "Bench Press")
        #expect(snapshot.lastDropSetRestSeconds == nil)
        #expect(snapshot.dropSetsLogged == 0)
        #expect(snapshot.canUseLastDropSetRest == false)
        #expect(
            AllaniteAskFitLog.useNextExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == AllaniteAskFitLog.noDropSetRestDialog
        )
        #expect(
            AllaniteAskFitLog.nextExerciseLastDropSetRestDialog(snapshot: snapshot)
                == AllaniteAskFitLog.noDropSetRestDialog
        )
        #expect(
            AllaniteAskFitLog.nextExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == AllaniteAskFitLog.noDropSetsDialog
        )
    }

    @Test func laterDropSetRestOnNextRowBeatsEarlierOnSameRow() {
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
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 175,
                            reps: 8,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 145, reps: 8)]
                        )
                    ]
                )]
        )
        let now = Date()
        let snapshot = AllaniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastDropSetRestSeconds == 90)
        #expect(snapshot.dropSetsLogged == 2)
        #expect(
            AllaniteAskFitLog.nextExerciseLastDropSetRestDialog(snapshot: snapshot)
                == "Last drop set rest next exercise was 1 minute, 30 seconds on Bench Press."
        )
        #expect(
            AllaniteAskFitLog.nextExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == "2 drop sets logged on Bench Press."
        )
    }

    @Test func dropSegmentsOnWorkingTypedSetStillCountAsADropSetOnNext() {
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
                            restTime: 55,
                            timestamp: Date(),
                            setType: .working,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        )
                    ]
                )]
        )
        let now = Date()
        let snapshot = AllaniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastDropSetRestSeconds == 55)
        #expect(snapshot.dropSetsLogged == 1)
        #expect(snapshot.canUseLastDropSetRest)
        #expect(
            AllaniteAskFitLog.nextExerciseLastDropSetRestDialog(snapshot: snapshot)
                == "Last drop set rest next exercise was 55 seconds on Bench Press."
        )
    }

    @Test func nextCardioDoesNotInventDropSetRestOrDropSets() {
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
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 0, reps: 8)],
                            cardioMetrics: CardioMetrics(durationSec: 45 * 60)
                        )
                    ]
                )]
        )
        let now = Date()
        let snapshot = AllaniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.nextExerciseName == "Zone 2")
        #expect(snapshot.lastDropSetRestSeconds == nil)
        #expect(snapshot.dropSetsLogged == 0)
        #expect(snapshot.canUseLastDropSetRest == false)
        #expect(
            AllaniteAskFitLog.useNextExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == AllaniteAskFitLog.noDropSetRestDialog
        )
        #expect(
            AllaniteAskFitLog.nextExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == AllaniteAskFitLog.noDropSetsDialog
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
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        )
                    ]
                )]
        )
        let now = Date()
        let idle = AllaniteAskFitLog.querySnapshot(inProgress: live, restEndsAt: nil, now: now)
        #expect(idle.canUseLastDropSetRest == false)
        #expect(
            AllaniteAskFitLog.useNextExerciseLastDropSetRestDialog(snapshot: idle, now: now)
                == AllaniteAskFitLog.noRestTimerDialog
        )
        #expect(
            AllaniteAskFitLog.nextExerciseLastDropSetRestDialog(snapshot: idle)
                == "Last drop set rest next exercise was 1 minute, 30 seconds on Bench Press."
        )
        #expect(
            AllaniteAskFitLog.nextExerciseDropSetsLoggedDialog(snapshot: idle)
                == "1 drop set logged on Bench Press."
        )

        let expired = AllaniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(-5),
            now: now
        )
        #expect(expired.canUseLastDropSetRest == false)
        #expect(
            AllaniteAskFitLog.useNextExerciseLastDropSetRestDialog(snapshot: expired, now: now)
                == AllaniteAskFitLog.noRestTimerDialog
        )
    }

    @Test func remainingOneSecondCanUseNextLastDropSetRestWithoutStartingRest() {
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
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        )
                    ]
                )]
        )
        let now = Date()
        let snapshot = AllaniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(1),
            now: now
        )
        #expect(snapshot.canUseLastDropSetRest)
        #expect(AllaniteAskFitLog.lastDropSetRestTargetSeconds(snapshot: snapshot) == 210)
        #expect(
            AllaniteAskFitLog.useNextExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Rest now 3 minutes, 30 seconds."
        )
    }

    @Test func dropSetRestAboveCapStopsAtTenMinutesAndDoesNotSkip() {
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
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        )
                    ]
                )]
        )
        let now = Date()
        let snapshot = AllaniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastDropSetRestSeconds == 900)
        #expect(AllaniteAskFitLog.lastDropSetRestTargetSeconds(snapshot: snapshot) == 600)
        #expect(
            AllaniteAskFitLog.useNextExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Rest now 10 minutes."
        )
        #expect(snapshot.canUseLastDropSetRest)
    }

    @Test func zeroDropSetRestSkipsThatSetForRestButStillCountsTheSet() {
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
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 175,
                            reps: 8,
                            restTime: 0,
                            timestamp: Date(),
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 145, reps: 8)]
                        )
                    ]
                )]
        )
        let now = Date()
        let snapshot = AllaniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastDropSetRestSeconds == 60)
        #expect(snapshot.dropSetsLogged == 2)
        #expect(AllaniteAskFitLog.lastDropSetRestTargetSeconds(snapshot: snapshot) == 60)
        #expect(
            AllaniteAskFitLog.useNextExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute."
        )
        #expect(
            AllaniteAskFitLog.nextExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == "2 drop sets logged on Bench Press."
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
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        )
                    ]
                )]
        )
        let now = Date()
        let finishedSnapshot = AllaniteAskFitLog.querySnapshot(
            inProgress: finished,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(finishedSnapshot.inProgressWorkoutName == nil)
        #expect(finishedSnapshot.canUseLastDropSetRest == false)
        #expect(
            AllaniteAskFitLog.useNextExerciseLastDropSetRestDialog(snapshot: finishedSnapshot, now: now)
                == AllaniteAskFitLog.noInProgressDialog
        )
        #expect(
            AllaniteAskFitLog.nextExerciseLastDropSetRestDialog(snapshot: finishedSnapshot)
                == AllaniteAskFitLog.noInProgressDialog
        )
        #expect(
            AllaniteAskFitLog.nextExerciseDropSetsLoggedDialog(snapshot: finishedSnapshot)
                == AllaniteAskFitLog.noInProgressDialog
        )

        let missing = AllaniteAskFitLog.querySnapshot(inProgress: nil, restEndsAt: nil)
        #expect(
            AllaniteAskFitLog.nextExerciseDropSetsLoggedDialog(snapshot: missing)
                == AllaniteAskFitLog.noInProgressDialog
        )
    }

    @Test func noExerciseInFocusStaysQuietEvenWhenLaterRowsHaveDropSetRest() {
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
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        )
                    ]
                )]
        )
        let now = Date()
        let snapshot = AllaniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == nil)
        #expect(snapshot.nextExerciseName == nil)
        #expect(snapshot.canUseLastDropSetRest == false)
        #expect(
            AllaniteAskFitLog.useNextExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == AllaniteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            AllaniteAskFitLog.nextExerciseLastDropSetRestDialog(snapshot: snapshot)
                == AllaniteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            AllaniteAskFitLog.nextExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == AllaniteAskFitLog.noExerciseInFocusDialog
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
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = AllaniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Bench Press")
        #expect(snapshot.nextExerciseName == nil)
        #expect(snapshot.canUseLastDropSetRest == false)
        #expect(
            AllaniteAskFitLog.useNextExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == AllaniteAskFitLog.noNextExerciseDialog
        )
        #expect(
            AllaniteAskFitLog.nextExerciseLastDropSetRestDialog(snapshot: snapshot)
                == AllaniteAskFitLog.noNextExerciseDialog
        )
        #expect(
            AllaniteAskFitLog.nextExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == AllaniteAskFitLog.noNextExerciseDialog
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
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 30, reps: 12)]
                        )
                    ]
                )],
            activeExerciseIds: [inclineId]
        )
        let now = Date()
        let snapshot = AllaniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.nextIsPlaceholder)
        #expect(snapshot.lastDropSetRestSeconds == nil)
        #expect(snapshot.canUseLastDropSetRest == false)
        #expect(
            AllaniteAskFitLog.nextExerciseLastDropSetRestDialog(snapshot: snapshot)
                == "Push A still has an open slot."
        )
        #expect(
            AllaniteAskFitLog.useNextExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Push A still has an open slot."
        )
    }

    @Test func warmupAndWorkingOnlyOnNextDoNotInventDropSetRest() {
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
                            restTime: 60,
                            timestamp: Date(),
                            setType: .working
                        )
                    ]
                )]
        )
        let now = Date()
        let snapshot = AllaniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastDropSetRestSeconds == nil)
        #expect(snapshot.dropSetsLogged == 0)
        #expect(snapshot.canUseLastDropSetRest == false)
        #expect(
            AllaniteAskFitLog.nextExerciseLastDropSetRestDialog(snapshot: snapshot)
                == AllaniteAskFitLog.noDropSetRestDialog
        )
        #expect(
            AllaniteAskFitLog.useNextExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == AllaniteAskFitLog.noDropSetRestDialog
        )
        #expect(
            AllaniteAskFitLog.nextExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == AllaniteAskFitLog.noDropSetsDialog
        )
    }

    @Test func nextDropSetRestStillAppliesWhenFocusedIsIncomplete() {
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
                            setType: .dropSet,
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
        let snapshot = AllaniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.isReadyToFinish == false)
        #expect(snapshot.canUseLastDropSetRest)
        #expect(snapshot.dropSetsLogged == 1)
        #expect(
            AllaniteAskFitLog.nextExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == "1 drop set logged on Bench Press."
        )
        #expect(
            AllaniteAskFitLog.useNextExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Rest now 45 seconds."
        )
    }

    @Test func allaniteSessionSnapshotRoundTripsThroughIntentBridge() {
        let original = FitLogIntentBridge.AllaniteSessionSnapshot(
            inProgressWorkoutName: "Push A",
            focusedExerciseName: "Incline Press",
            focusedIsIncomplete: true,
            focusedIsPlaceholder: false,
            nextExerciseName: "Bench Press",
            nextIsIncomplete: false,
            nextIsPlaceholder: false,
            lastDropSetRestSeconds: 40,
            lastDropSetRestExerciseName: "Bench Press",
            dropSetsLogged: 2,
            canUseLastDropSetRest: true,
            restEndsAtEpoch: 1_700_000_090,
            hasOpenPlaceholder: false,
            isReadyToFinish: false
        )
        FitLogIntentBridge.publishAllaniteSessionSnapshot(original)
        let loaded = FitLogIntentBridge.loadAllaniteSessionSnapshot()
        #expect(loaded == original)

        let restEnds = Date(timeIntervalSince1970: Date().timeIntervalSince1970 + 45)
        FitLogIntentBridge.publishAllaniteRestEndsAt(restEnds)
        let loadedRest = FitLogIntentBridge.loadAllaniteRestEndsAt()
        #expect(loadedRest != nil)
        #expect(AllaniteAskFitLog.remainingRestSeconds(restEndsAt: loadedRest) != nil)

        FitLogIntentBridge.publishAllaniteRestEndsAt(Date().addingTimeInterval(-5))
        #expect(FitLogIntentBridge.loadAllaniteRestEndsAt() == nil)

        FitLogIntentBridge.queueUseNextExerciseLastDropSetRestTime()
        #expect(FitLogIntentBridge.consumePendingUseNextExerciseLastDropSetRestTime())
        #expect(FitLogIntentBridge.consumePendingUseNextExerciseLastDropSetRestTime() == false)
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

//
//  ChalcopyriteAskFitLogTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct ChalcopyriteAskFitLogTests {

    @Test func nextLastFailureRestIgnoresFocusedAndSkipsWarmupAndWorkingOnNext() {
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
                            setType: .failure,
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
                            setType: .failure,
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
        let snapshot = ChalcopyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Push A")
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.nextExerciseName == "Bench Press")
        #expect(snapshot.lastFailureRestSeconds == 180)
        #expect(snapshot.lastFailureRestExerciseName == "Bench Press")
        #expect(snapshot.failureSetsLogged == 1)
        #expect(snapshot.canUseLastFailureRest)
        #expect(ChalcopyriteAskFitLog.lastFailureRestTargetSeconds(snapshot: snapshot) == 180)
        #expect(
            ChalcopyriteAskFitLog.useNextExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Rest now 3 minutes."
        )
        #expect(
            ChalcopyriteAskFitLog.nextExerciseLastFailureRestDialog(snapshot: snapshot)
                == "Last failure rest next exercise was 3 minutes on Bench Press."
        )
        #expect(
            ChalcopyriteAskFitLog.nextExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == "1 failure set logged on Bench Press."
        )
    }

    @Test func nextWorkingOnlyDoesNotBorrowLastFailureRestFromFocusedOrTwoForward() {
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
                            setType: .failure,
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
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 30, reps: 12)]
                        )
                    ]
                )]
        )
        let now = Date()
        let snapshot = ChalcopyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.nextExerciseName == "Bench Press")
        #expect(snapshot.lastFailureRestSeconds == nil)
        #expect(snapshot.failureSetsLogged == 0)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            ChalcopyriteAskFitLog.useNextExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == ChalcopyriteAskFitLog.noFailureRestDialog
        )
        #expect(
            ChalcopyriteAskFitLog.nextExerciseLastFailureRestDialog(snapshot: snapshot)
                == ChalcopyriteAskFitLog.noFailureRestDialog
        )
        #expect(
            ChalcopyriteAskFitLog.nextExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == ChalcopyriteAskFitLog.noFailureSetsDialog
        )
    }

    @Test func laterFailureRestOnNextRowBeatsEarlierOnSameRow() {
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
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 175,
                            reps: 8,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 145, reps: 8)]
                        )
                    ]
                )]
        )
        let now = Date()
        let snapshot = ChalcopyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastFailureRestSeconds == 90)
        #expect(snapshot.failureSetsLogged == 2)
        #expect(
            ChalcopyriteAskFitLog.nextExerciseLastFailureRestDialog(snapshot: snapshot)
                == "Last failure rest next exercise was 1 minute, 30 seconds on Bench Press."
        )
        #expect(
            ChalcopyriteAskFitLog.nextExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == "2 failure sets logged on Bench Press."
        )
    }

    @Test func dropSegmentsOnWorkingTypedSetDoNotCountAsFailureOnNext() {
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
                            setType: .amrap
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
        let snapshot = ChalcopyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastFailureRestSeconds == nil)
        #expect(snapshot.failureSetsLogged == 0)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            ChalcopyriteAskFitLog.nextExerciseLastFailureRestDialog(snapshot: snapshot)
                == ChalcopyriteAskFitLog.noFailureRestDialog
        )
        #expect(
            ChalcopyriteAskFitLog.nextExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == ChalcopyriteAskFitLog.noFailureSetsDialog
        )
    }

    @Test func nextCardioDoesNotInventFailureRestOrFailureSets() {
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
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 0, reps: 8)],
                            cardioMetrics: CardioMetrics(durationSec: 45 * 60)
                        )
                    ]
                )]
        )
        let now = Date()
        let snapshot = ChalcopyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.nextExerciseName == "Zone 2")
        #expect(snapshot.lastFailureRestSeconds == nil)
        #expect(snapshot.failureSetsLogged == 0)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            ChalcopyriteAskFitLog.useNextExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == ChalcopyriteAskFitLog.noFailureRestDialog
        )
        #expect(
            ChalcopyriteAskFitLog.nextExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == ChalcopyriteAskFitLog.noFailureSetsDialog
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
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        )
                    ]
                )]
        )
        let now = Date()
        let idle = ChalcopyriteAskFitLog.querySnapshot(inProgress: live, restEndsAt: nil, now: now)
        #expect(idle.canUseLastFailureRest == false)
        #expect(
            ChalcopyriteAskFitLog.useNextExerciseLastFailureRestDialog(snapshot: idle, now: now)
                == ChalcopyriteAskFitLog.noRestTimerDialog
        )
        #expect(
            ChalcopyriteAskFitLog.nextExerciseLastFailureRestDialog(snapshot: idle)
                == "Last failure rest next exercise was 1 minute, 30 seconds on Bench Press."
        )
        #expect(
            ChalcopyriteAskFitLog.nextExerciseFailureSetsLoggedDialog(snapshot: idle)
                == "1 failure set logged on Bench Press."
        )

        let expired = ChalcopyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(-5),
            now: now
        )
        #expect(expired.canUseLastFailureRest == false)
        #expect(
            ChalcopyriteAskFitLog.useNextExerciseLastFailureRestDialog(snapshot: expired, now: now)
                == ChalcopyriteAskFitLog.noRestTimerDialog
        )
    }

    @Test func remainingOneSecondCanUseNextLastFailureRestWithoutStartingRest() {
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
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        )
                    ]
                )]
        )
        let now = Date()
        let snapshot = ChalcopyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(1),
            now: now
        )
        #expect(snapshot.canUseLastFailureRest)
        #expect(ChalcopyriteAskFitLog.lastFailureRestTargetSeconds(snapshot: snapshot) == 210)
        #expect(
            ChalcopyriteAskFitLog.useNextExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Rest now 3 minutes, 30 seconds."
        )
    }

    @Test func failureRestAboveCapStopsAtTenMinutesAndDoesNotSkip() {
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
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        )
                    ]
                )]
        )
        let now = Date()
        let snapshot = ChalcopyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastFailureRestSeconds == 900)
        #expect(ChalcopyriteAskFitLog.lastFailureRestTargetSeconds(snapshot: snapshot) == 600)
        #expect(
            ChalcopyriteAskFitLog.useNextExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Rest now 10 minutes."
        )
        #expect(snapshot.canUseLastFailureRest)
    }

    @Test func zeroFailureRestSkipsThatSetForRestButStillCountsTheSet() {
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
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 175,
                            reps: 8,
                            restTime: 0,
                            timestamp: Date(),
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 145, reps: 8)]
                        )
                    ]
                )]
        )
        let now = Date()
        let snapshot = ChalcopyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastFailureRestSeconds == 60)
        #expect(snapshot.failureSetsLogged == 2)
        #expect(ChalcopyriteAskFitLog.lastFailureRestTargetSeconds(snapshot: snapshot) == 60)
        #expect(
            ChalcopyriteAskFitLog.useNextExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute."
        )
        #expect(
            ChalcopyriteAskFitLog.nextExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == "2 failure sets logged on Bench Press."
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
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        )
                    ]
                )]
        )
        let now = Date()
        let finishedSnapshot = ChalcopyriteAskFitLog.querySnapshot(
            inProgress: finished,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(finishedSnapshot.inProgressWorkoutName == nil)
        #expect(finishedSnapshot.canUseLastFailureRest == false)
        #expect(
            ChalcopyriteAskFitLog.useNextExerciseLastFailureRestDialog(snapshot: finishedSnapshot, now: now)
                == ChalcopyriteAskFitLog.noInProgressDialog
        )
        #expect(
            ChalcopyriteAskFitLog.nextExerciseLastFailureRestDialog(snapshot: finishedSnapshot)
                == ChalcopyriteAskFitLog.noInProgressDialog
        )
        #expect(
            ChalcopyriteAskFitLog.nextExerciseFailureSetsLoggedDialog(snapshot: finishedSnapshot)
                == ChalcopyriteAskFitLog.noInProgressDialog
        )

        let missing = ChalcopyriteAskFitLog.querySnapshot(inProgress: nil, restEndsAt: nil)
        #expect(
            ChalcopyriteAskFitLog.nextExerciseFailureSetsLoggedDialog(snapshot: missing)
                == ChalcopyriteAskFitLog.noInProgressDialog
        )
    }

    @Test func noExerciseInFocusStaysQuietEvenWhenLaterRowsHaveFailureRest() {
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
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        )
                    ]
                )]
        )
        let now = Date()
        let snapshot = ChalcopyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == nil)
        #expect(snapshot.nextExerciseName == nil)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            ChalcopyriteAskFitLog.useNextExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == ChalcopyriteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            ChalcopyriteAskFitLog.nextExerciseLastFailureRestDialog(snapshot: snapshot)
                == ChalcopyriteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            ChalcopyriteAskFitLog.nextExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == ChalcopyriteAskFitLog.noExerciseInFocusDialog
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
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ChalcopyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Bench Press")
        #expect(snapshot.nextExerciseName == nil)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            ChalcopyriteAskFitLog.useNextExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == ChalcopyriteAskFitLog.noNextExerciseDialog
        )
        #expect(
            ChalcopyriteAskFitLog.nextExerciseLastFailureRestDialog(snapshot: snapshot)
                == ChalcopyriteAskFitLog.noNextExerciseDialog
        )
        #expect(
            ChalcopyriteAskFitLog.nextExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == ChalcopyriteAskFitLog.noNextExerciseDialog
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
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 30, reps: 12)]
                        )
                    ]
                )],
            activeExerciseIds: [inclineId]
        )
        let now = Date()
        let snapshot = ChalcopyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.nextIsPlaceholder)
        #expect(snapshot.lastFailureRestSeconds == nil)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            ChalcopyriteAskFitLog.nextExerciseLastFailureRestDialog(snapshot: snapshot)
                == "Push A still has an open slot."
        )
        #expect(
            ChalcopyriteAskFitLog.useNextExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Push A still has an open slot."
        )
    }

    @Test func warmupAndWorkingOnlyOnNextDoNotInventFailureRest() {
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
        let snapshot = ChalcopyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastFailureRestSeconds == nil)
        #expect(snapshot.failureSetsLogged == 0)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            ChalcopyriteAskFitLog.nextExerciseLastFailureRestDialog(snapshot: snapshot)
                == ChalcopyriteAskFitLog.noFailureRestDialog
        )
        #expect(
            ChalcopyriteAskFitLog.useNextExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == ChalcopyriteAskFitLog.noFailureRestDialog
        )
        #expect(
            ChalcopyriteAskFitLog.nextExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == ChalcopyriteAskFitLog.noFailureSetsDialog
        )
    }

    @Test func nextFailureRestStillAppliesWhenFocusedIsIncomplete() {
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
                            setType: .failure,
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
        let snapshot = ChalcopyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.isReadyToFinish == false)
        #expect(snapshot.canUseLastFailureRest)
        #expect(snapshot.failureSetsLogged == 1)
        #expect(
            ChalcopyriteAskFitLog.nextExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == "1 failure set logged on Bench Press."
        )
        #expect(
            ChalcopyriteAskFitLog.useNextExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Rest now 45 seconds."
        )
    }

    @Test func chalcopyriteSessionSnapshotRoundTripsThroughIntentBridge() {
        let original = FitLogIntentBridge.ChalcopyriteSessionSnapshot(
            inProgressWorkoutName: "Push A",
            focusedExerciseName: "Incline Press",
            focusedIsIncomplete: true,
            focusedIsPlaceholder: false,
            nextExerciseName: "Bench Press",
            nextIsIncomplete: false,
            nextIsPlaceholder: false,
            lastFailureRestSeconds: 40,
            lastFailureRestExerciseName: "Bench Press",
            failureSetsLogged: 2,
            canUseLastFailureRest: true,
            restEndsAtEpoch: 1_700_000_090,
            hasOpenPlaceholder: false,
            isReadyToFinish: false
        )
        FitLogIntentBridge.publishChalcopyriteSessionSnapshot(original)
        let loaded = FitLogIntentBridge.loadChalcopyriteSessionSnapshot()
        #expect(loaded == original)

        let restEnds = Date(timeIntervalSince1970: Date().timeIntervalSince1970 + 45)
        FitLogIntentBridge.publishChalcopyriteRestEndsAt(restEnds)
        let loadedRest = FitLogIntentBridge.loadChalcopyriteRestEndsAt()
        #expect(loadedRest != nil)
        #expect(ChalcopyriteAskFitLog.remainingRestSeconds(restEndsAt: loadedRest) != nil)

        FitLogIntentBridge.publishChalcopyriteRestEndsAt(Date().addingTimeInterval(-5))
        #expect(FitLogIntentBridge.loadChalcopyriteRestEndsAt() == nil)

        FitLogIntentBridge.queueUseNextExerciseLastFailureRestTime()
        #expect(FitLogIntentBridge.consumePendingUseNextExerciseLastFailureRestTime())
        #expect(FitLogIntentBridge.consumePendingUseNextExerciseLastFailureRestTime() == false)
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

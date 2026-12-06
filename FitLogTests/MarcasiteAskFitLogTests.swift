//
//  MarcasiteAskFitLogTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct MarcasiteAskFitLogTests {

    @Test func previousLastFailureRestIgnoresFocusedAndSkipsWarmupAndWorkingOnPrevious() {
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
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = MarcasiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Push A")
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.previousExerciseName == "Bench Press")
        #expect(snapshot.lastFailureRestSeconds == 180)
        #expect(snapshot.lastFailureRestExerciseName == "Bench Press")
        #expect(snapshot.failureSetsLogged == 1)
        #expect(snapshot.canUseLastFailureRest)
        #expect(MarcasiteAskFitLog.lastFailureRestTargetSeconds(snapshot: snapshot) == 180)
        #expect(
            MarcasiteAskFitLog.usePreviousExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Rest now 3 minutes."
        )
        #expect(
            MarcasiteAskFitLog.previousExerciseLastFailureRestDialog(snapshot: snapshot)
                == "Last failure rest previous exercise was 3 minutes on Bench Press."
        )
        #expect(
            MarcasiteAskFitLog.previousExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == "1 failure set logged on Bench Press."
        )
    }

    @Test func previousWorkingOnlyDoesNotBorrowLastFailureRestFromFocusedOrTwoBack() {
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
                            setType: .failure,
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
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = MarcasiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.previousExerciseName == "Bench Press")
        #expect(snapshot.lastFailureRestSeconds == nil)
        #expect(snapshot.failureSetsLogged == 0)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            MarcasiteAskFitLog.usePreviousExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == MarcasiteAskFitLog.noFailureRestDialog
        )
        #expect(
            MarcasiteAskFitLog.previousExerciseLastFailureRestDialog(snapshot: snapshot)
                == MarcasiteAskFitLog.noFailureRestDialog
        )
        #expect(
            MarcasiteAskFitLog.previousExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == MarcasiteAskFitLog.noFailureSetsDialog
        )
    }

    @Test func laterFailureRestOnPreviousRowBeatsEarlierOnSameRow() {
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
        let snapshot = MarcasiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastFailureRestSeconds == 90)
        #expect(snapshot.failureSetsLogged == 2)
        #expect(
            MarcasiteAskFitLog.previousExerciseLastFailureRestDialog(snapshot: snapshot)
                == "Last failure rest previous exercise was 1 minute, 30 seconds on Bench Press."
        )
        #expect(
            MarcasiteAskFitLog.previousExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == "2 failure sets logged on Bench Press."
        )
    }

    @Test func dropSegmentsOnWorkingTypedSetDoNotCountAsFailureOnPrevious() {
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
        let snapshot = MarcasiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastFailureRestSeconds == nil)
        #expect(snapshot.failureSetsLogged == 0)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            MarcasiteAskFitLog.previousExerciseLastFailureRestDialog(snapshot: snapshot)
                == MarcasiteAskFitLog.noFailureRestDialog
        )
        #expect(
            MarcasiteAskFitLog.previousExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == MarcasiteAskFitLog.noFailureSetsDialog
        )
    }

    @Test func previousCardioDoesNotInventFailureRestOrFailureSets() {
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
                            setType: .failure,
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
        let snapshot = MarcasiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.previousExerciseName == "Zone 2")
        #expect(snapshot.lastFailureRestSeconds == nil)
        #expect(snapshot.failureSetsLogged == 0)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            MarcasiteAskFitLog.usePreviousExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == MarcasiteAskFitLog.noFailureRestDialog
        )
        #expect(
            MarcasiteAskFitLog.previousExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == MarcasiteAskFitLog.noFailureSetsDialog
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
                            setType: .failure,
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
        let idle = MarcasiteAskFitLog.querySnapshot(inProgress: live, restEndsAt: nil, now: now)
        #expect(idle.canUseLastFailureRest == false)
        #expect(
            MarcasiteAskFitLog.usePreviousExerciseLastFailureRestDialog(snapshot: idle, now: now)
                == MarcasiteAskFitLog.noRestTimerDialog
        )
        #expect(
            MarcasiteAskFitLog.previousExerciseLastFailureRestDialog(snapshot: idle)
                == "Last failure rest previous exercise was 1 minute, 30 seconds on Bench Press."
        )
        #expect(
            MarcasiteAskFitLog.previousExerciseFailureSetsLoggedDialog(snapshot: idle)
                == "1 failure set logged on Bench Press."
        )

        let expired = MarcasiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(-5),
            now: now
        )
        #expect(expired.canUseLastFailureRest == false)
        #expect(
            MarcasiteAskFitLog.usePreviousExerciseLastFailureRestDialog(snapshot: expired, now: now)
                == MarcasiteAskFitLog.noRestTimerDialog
        )
    }

    @Test func remainingOneSecondCanUsePreviousLastFailureRestWithoutStartingRest() {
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
                            setType: .failure,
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
        let snapshot = MarcasiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(1),
            now: now
        )
        #expect(snapshot.canUseLastFailureRest)
        #expect(MarcasiteAskFitLog.lastFailureRestTargetSeconds(snapshot: snapshot) == 210)
        #expect(
            MarcasiteAskFitLog.usePreviousExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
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
        let snapshot = MarcasiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastFailureRestSeconds == 900)
        #expect(MarcasiteAskFitLog.lastFailureRestTargetSeconds(snapshot: snapshot) == 600)
        #expect(
            MarcasiteAskFitLog.usePreviousExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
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
        let snapshot = MarcasiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastFailureRestSeconds == 60)
        #expect(snapshot.failureSetsLogged == 2)
        #expect(MarcasiteAskFitLog.lastFailureRestTargetSeconds(snapshot: snapshot) == 60)
        #expect(
            MarcasiteAskFitLog.usePreviousExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute."
        )
        #expect(
            MarcasiteAskFitLog.previousExerciseFailureSetsLoggedDialog(snapshot: snapshot)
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
        let finishedSnapshot = MarcasiteAskFitLog.querySnapshot(
            inProgress: finished,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(finishedSnapshot.inProgressWorkoutName == nil)
        #expect(finishedSnapshot.canUseLastFailureRest == false)
        #expect(
            MarcasiteAskFitLog.usePreviousExerciseLastFailureRestDialog(snapshot: finishedSnapshot, now: now)
                == MarcasiteAskFitLog.noInProgressDialog
        )
        #expect(
            MarcasiteAskFitLog.previousExerciseLastFailureRestDialog(snapshot: finishedSnapshot)
                == MarcasiteAskFitLog.noInProgressDialog
        )
        #expect(
            MarcasiteAskFitLog.previousExerciseFailureSetsLoggedDialog(snapshot: finishedSnapshot)
                == MarcasiteAskFitLog.noInProgressDialog
        )

        let missing = MarcasiteAskFitLog.querySnapshot(inProgress: nil, restEndsAt: nil)
        #expect(
            MarcasiteAskFitLog.previousExerciseFailureSetsLoggedDialog(snapshot: missing)
                == MarcasiteAskFitLog.noInProgressDialog
        )
    }

    @Test func noExerciseInFocusStaysQuietEvenWhenEarlierRowsHaveFailureRest() {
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
                            setType: .failure,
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
        let snapshot = MarcasiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == nil)
        #expect(snapshot.previousExerciseName == nil)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            MarcasiteAskFitLog.usePreviousExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == MarcasiteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            MarcasiteAskFitLog.previousExerciseLastFailureRestDialog(snapshot: snapshot)
                == MarcasiteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            MarcasiteAskFitLog.previousExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == MarcasiteAskFitLog.noExerciseInFocusDialog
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
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = MarcasiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Bench Press")
        #expect(snapshot.previousExerciseName == nil)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            MarcasiteAskFitLog.usePreviousExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == MarcasiteAskFitLog.noPreviousExerciseDialog
        )
        #expect(
            MarcasiteAskFitLog.previousExerciseLastFailureRestDialog(snapshot: snapshot)
                == MarcasiteAskFitLog.noPreviousExerciseDialog
        )
        #expect(
            MarcasiteAskFitLog.previousExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == MarcasiteAskFitLog.noPreviousExerciseDialog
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
                            setType: .failure,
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
        let snapshot = MarcasiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.previousIsPlaceholder)
        #expect(snapshot.lastFailureRestSeconds == nil)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            MarcasiteAskFitLog.previousExerciseLastFailureRestDialog(snapshot: snapshot)
                == "Push A still has an open slot."
        )
        #expect(
            MarcasiteAskFitLog.usePreviousExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Push A still has an open slot."
        )
    }

    @Test func warmupAndWorkingOnlyOnPreviousDoNotInventFailureRest() {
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
        let snapshot = MarcasiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastFailureRestSeconds == nil)
        #expect(snapshot.failureSetsLogged == 0)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            MarcasiteAskFitLog.previousExerciseLastFailureRestDialog(snapshot: snapshot)
                == MarcasiteAskFitLog.noFailureRestDialog
        )
        #expect(
            MarcasiteAskFitLog.usePreviousExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == MarcasiteAskFitLog.noFailureRestDialog
        )
        #expect(
            MarcasiteAskFitLog.previousExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == MarcasiteAskFitLog.noFailureSetsDialog
        )
    }

    @Test func previousFailureRestStillAppliesWhenFocusedIsIncomplete() {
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
        let snapshot = MarcasiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.isReadyToFinish == false)
        #expect(snapshot.canUseLastFailureRest)
        #expect(snapshot.failureSetsLogged == 1)
        #expect(
            MarcasiteAskFitLog.previousExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == "1 failure set logged on Bench Press."
        )
        #expect(
            MarcasiteAskFitLog.usePreviousExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Rest now 45 seconds."
        )
    }

    @Test func marcasiteSessionSnapshotRoundTripsThroughIntentBridge() {
        let original = FitLogIntentBridge.MarcasiteSessionSnapshot(
            inProgressWorkoutName: "Push A",
            focusedExerciseName: "Incline Press",
            focusedIsIncomplete: true,
            focusedIsPlaceholder: false,
            previousExerciseName: "Bench Press",
            previousIsIncomplete: false,
            previousIsPlaceholder: false,
            lastFailureRestSeconds: 40,
            lastFailureRestExerciseName: "Bench Press",
            failureSetsLogged: 2,
            canUseLastFailureRest: true,
            restEndsAtEpoch: 1_700_000_090,
            hasOpenPlaceholder: false,
            isReadyToFinish: false
        )
        FitLogIntentBridge.publishMarcasiteSessionSnapshot(original)
        let loaded = FitLogIntentBridge.loadMarcasiteSessionSnapshot()
        #expect(loaded == original)

        let restEnds = Date(timeIntervalSince1970: Date().timeIntervalSince1970 + 45)
        FitLogIntentBridge.publishMarcasiteRestEndsAt(restEnds)
        let loadedRest = FitLogIntentBridge.loadMarcasiteRestEndsAt()
        #expect(loadedRest != nil)
        #expect(MarcasiteAskFitLog.remainingRestSeconds(restEndsAt: loadedRest) != nil)

        FitLogIntentBridge.publishMarcasiteRestEndsAt(Date().addingTimeInterval(-5))
        #expect(FitLogIntentBridge.loadMarcasiteRestEndsAt() == nil)

        FitLogIntentBridge.queueUsePreviousExerciseLastFailureRestTime()
        #expect(FitLogIntentBridge.consumePendingUsePreviousExerciseLastFailureRestTime())
        #expect(FitLogIntentBridge.consumePendingUsePreviousExerciseLastFailureRestTime() == false)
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

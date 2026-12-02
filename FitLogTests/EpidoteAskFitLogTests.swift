//
//  EpidoteAskFitLogTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct EpidoteAskFitLogTests {

    @Test func previousLastDropSetRestIgnoresFocusedAndSkipsWarmupAndWorkingOnPrevious() {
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
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = EpidoteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Push A")
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.previousExerciseName == "Bench Press")
        #expect(snapshot.lastDropSetRestSeconds == 180)
        #expect(snapshot.lastDropSetRestExerciseName == "Bench Press")
        #expect(snapshot.dropSetsLogged == 1)
        #expect(snapshot.canUseLastDropSetRest)
        #expect(EpidoteAskFitLog.lastDropSetRestTargetSeconds(snapshot: snapshot) == 180)
        #expect(
            EpidoteAskFitLog.usePreviousExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Rest now 3 minutes."
        )
        #expect(
            EpidoteAskFitLog.previousExerciseLastDropSetRestDialog(snapshot: snapshot)
                == "Last drop set rest previous exercise was 3 minutes on Bench Press."
        )
        #expect(
            EpidoteAskFitLog.previousExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == "1 drop set logged on Bench Press."
        )
    }

    @Test func previousWorkingOnlyDoesNotBorrowLastDropSetRestFromFocusedOrTwoBack() {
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
                            setType: .dropSet,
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
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = EpidoteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.previousExerciseName == "Bench Press")
        #expect(snapshot.lastDropSetRestSeconds == nil)
        #expect(snapshot.dropSetsLogged == 0)
        #expect(snapshot.canUseLastDropSetRest == false)
        #expect(
            EpidoteAskFitLog.usePreviousExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == EpidoteAskFitLog.noDropSetRestDialog
        )
        #expect(
            EpidoteAskFitLog.previousExerciseLastDropSetRestDialog(snapshot: snapshot)
                == EpidoteAskFitLog.noDropSetRestDialog
        )
        #expect(
            EpidoteAskFitLog.previousExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == EpidoteAskFitLog.noDropSetsDialog
        )
    }

    @Test func laterDropSetRestOnPreviousRowBeatsEarlierOnSameRow() {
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
        let snapshot = EpidoteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastDropSetRestSeconds == 90)
        #expect(snapshot.dropSetsLogged == 2)
        #expect(
            EpidoteAskFitLog.previousExerciseLastDropSetRestDialog(snapshot: snapshot)
                == "Last drop set rest previous exercise was 1 minute, 30 seconds on Bench Press."
        )
        #expect(
            EpidoteAskFitLog.previousExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == "2 drop sets logged on Bench Press."
        )
    }

    @Test func dropSegmentsOnWorkingTypedSetStillCountAsADropSetOnPrevious() {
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
                            timestamp: Date(),
                            setType: .working,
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
        let snapshot = EpidoteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastDropSetRestSeconds == 55)
        #expect(snapshot.dropSetsLogged == 1)
        #expect(snapshot.canUseLastDropSetRest)
        #expect(
            EpidoteAskFitLog.previousExerciseLastDropSetRestDialog(snapshot: snapshot)
                == "Last drop set rest previous exercise was 55 seconds on Bench Press."
        )
    }

    @Test func previousCardioDoesNotInventDropSetRestOrDropSets() {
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
                            setType: .dropSet,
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
        let snapshot = EpidoteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.previousExerciseName == "Zone 2")
        #expect(snapshot.lastDropSetRestSeconds == nil)
        #expect(snapshot.dropSetsLogged == 0)
        #expect(snapshot.canUseLastDropSetRest == false)
        #expect(
            EpidoteAskFitLog.usePreviousExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == EpidoteAskFitLog.noDropSetRestDialog
        )
        #expect(
            EpidoteAskFitLog.previousExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == EpidoteAskFitLog.noDropSetsDialog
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
                            setType: .dropSet,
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
        let idle = EpidoteAskFitLog.querySnapshot(inProgress: live, restEndsAt: nil, now: now)
        #expect(idle.canUseLastDropSetRest == false)
        #expect(
            EpidoteAskFitLog.usePreviousExerciseLastDropSetRestDialog(snapshot: idle, now: now)
                == EpidoteAskFitLog.noRestTimerDialog
        )
        #expect(
            EpidoteAskFitLog.previousExerciseLastDropSetRestDialog(snapshot: idle)
                == "Last drop set rest previous exercise was 1 minute, 30 seconds on Bench Press."
        )
        #expect(
            EpidoteAskFitLog.previousExerciseDropSetsLoggedDialog(snapshot: idle)
                == "1 drop set logged on Bench Press."
        )

        let expired = EpidoteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(-5),
            now: now
        )
        #expect(expired.canUseLastDropSetRest == false)
        #expect(
            EpidoteAskFitLog.usePreviousExerciseLastDropSetRestDialog(snapshot: expired, now: now)
                == EpidoteAskFitLog.noRestTimerDialog
        )
    }

    @Test func remainingOneSecondCanUsePreviousLastDropSetRestWithoutStartingRest() {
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
                            setType: .dropSet,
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
        let snapshot = EpidoteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(1),
            now: now
        )
        #expect(snapshot.canUseLastDropSetRest)
        #expect(EpidoteAskFitLog.lastDropSetRestTargetSeconds(snapshot: snapshot) == 210)
        #expect(
            EpidoteAskFitLog.usePreviousExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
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
        let snapshot = EpidoteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastDropSetRestSeconds == 900)
        #expect(EpidoteAskFitLog.lastDropSetRestTargetSeconds(snapshot: snapshot) == 600)
        #expect(
            EpidoteAskFitLog.usePreviousExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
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
        let snapshot = EpidoteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastDropSetRestSeconds == 60)
        #expect(snapshot.dropSetsLogged == 2)
        #expect(EpidoteAskFitLog.lastDropSetRestTargetSeconds(snapshot: snapshot) == 60)
        #expect(
            EpidoteAskFitLog.usePreviousExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute."
        )
        #expect(
            EpidoteAskFitLog.previousExerciseDropSetsLoggedDialog(snapshot: snapshot)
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
        let finishedSnapshot = EpidoteAskFitLog.querySnapshot(
            inProgress: finished,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(finishedSnapshot.inProgressWorkoutName == nil)
        #expect(finishedSnapshot.canUseLastDropSetRest == false)
        #expect(
            EpidoteAskFitLog.usePreviousExerciseLastDropSetRestDialog(snapshot: finishedSnapshot, now: now)
                == EpidoteAskFitLog.noInProgressDialog
        )
        #expect(
            EpidoteAskFitLog.previousExerciseLastDropSetRestDialog(snapshot: finishedSnapshot)
                == EpidoteAskFitLog.noInProgressDialog
        )
        #expect(
            EpidoteAskFitLog.previousExerciseDropSetsLoggedDialog(snapshot: finishedSnapshot)
                == EpidoteAskFitLog.noInProgressDialog
        )

        let missing = EpidoteAskFitLog.querySnapshot(inProgress: nil, restEndsAt: nil)
        #expect(
            EpidoteAskFitLog.previousExerciseDropSetsLoggedDialog(snapshot: missing)
                == EpidoteAskFitLog.noInProgressDialog
        )
    }

    @Test func noExerciseInFocusStaysQuietEvenWhenEarlierRowsHaveDropSetRest() {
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
                            setType: .dropSet,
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
        let snapshot = EpidoteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == nil)
        #expect(snapshot.previousExerciseName == nil)
        #expect(snapshot.canUseLastDropSetRest == false)
        #expect(
            EpidoteAskFitLog.usePreviousExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == EpidoteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            EpidoteAskFitLog.previousExerciseLastDropSetRestDialog(snapshot: snapshot)
                == EpidoteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            EpidoteAskFitLog.previousExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == EpidoteAskFitLog.noExerciseInFocusDialog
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
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = EpidoteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Bench Press")
        #expect(snapshot.previousExerciseName == nil)
        #expect(snapshot.canUseLastDropSetRest == false)
        #expect(
            EpidoteAskFitLog.usePreviousExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == EpidoteAskFitLog.noPreviousExerciseDialog
        )
        #expect(
            EpidoteAskFitLog.previousExerciseLastDropSetRestDialog(snapshot: snapshot)
                == EpidoteAskFitLog.noPreviousExerciseDialog
        )
        #expect(
            EpidoteAskFitLog.previousExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == EpidoteAskFitLog.noPreviousExerciseDialog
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
                            setType: .dropSet,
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
        let snapshot = EpidoteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.previousIsPlaceholder)
        #expect(snapshot.lastDropSetRestSeconds == nil)
        #expect(snapshot.canUseLastDropSetRest == false)
        #expect(
            EpidoteAskFitLog.previousExerciseLastDropSetRestDialog(snapshot: snapshot)
                == "Push A still has an open slot."
        )
        #expect(
            EpidoteAskFitLog.usePreviousExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Push A still has an open slot."
        )
    }

    @Test func warmupAndWorkingOnlyOnPreviousDoNotInventDropSetRest() {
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
        let snapshot = EpidoteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastDropSetRestSeconds == nil)
        #expect(snapshot.dropSetsLogged == 0)
        #expect(snapshot.canUseLastDropSetRest == false)
        #expect(
            EpidoteAskFitLog.previousExerciseLastDropSetRestDialog(snapshot: snapshot)
                == EpidoteAskFitLog.noDropSetRestDialog
        )
        #expect(
            EpidoteAskFitLog.usePreviousExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == EpidoteAskFitLog.noDropSetRestDialog
        )
        #expect(
            EpidoteAskFitLog.previousExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == EpidoteAskFitLog.noDropSetsDialog
        )
    }

    @Test func previousDropSetRestStillAppliesWhenFocusedIsIncomplete() {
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
        let snapshot = EpidoteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.isReadyToFinish == false)
        #expect(snapshot.canUseLastDropSetRest)
        #expect(snapshot.dropSetsLogged == 1)
        #expect(
            EpidoteAskFitLog.previousExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == "1 drop set logged on Bench Press."
        )
        #expect(
            EpidoteAskFitLog.usePreviousExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Rest now 45 seconds."
        )
    }

    @Test func epidoteSessionSnapshotRoundTripsThroughIntentBridge() {
        let original = FitLogIntentBridge.EpidoteSessionSnapshot(
            inProgressWorkoutName: "Push A",
            focusedExerciseName: "Incline Press",
            focusedIsIncomplete: true,
            focusedIsPlaceholder: false,
            previousExerciseName: "Bench Press",
            previousIsIncomplete: false,
            previousIsPlaceholder: false,
            lastDropSetRestSeconds: 40,
            lastDropSetRestExerciseName: "Bench Press",
            dropSetsLogged: 2,
            canUseLastDropSetRest: true,
            restEndsAtEpoch: 1_700_000_090,
            hasOpenPlaceholder: false,
            isReadyToFinish: false
        )
        FitLogIntentBridge.publishEpidoteSessionSnapshot(original)
        let loaded = FitLogIntentBridge.loadEpidoteSessionSnapshot()
        #expect(loaded == original)

        let restEnds = Date(timeIntervalSince1970: Date().timeIntervalSince1970 + 45)
        FitLogIntentBridge.publishEpidoteRestEndsAt(restEnds)
        let loadedRest = FitLogIntentBridge.loadEpidoteRestEndsAt()
        #expect(loadedRest != nil)
        #expect(EpidoteAskFitLog.remainingRestSeconds(restEndsAt: loadedRest) != nil)

        FitLogIntentBridge.publishEpidoteRestEndsAt(Date().addingTimeInterval(-5))
        #expect(FitLogIntentBridge.loadEpidoteRestEndsAt() == nil)

        FitLogIntentBridge.queueUsePreviousExerciseLastDropSetRestTime()
        #expect(FitLogIntentBridge.consumePendingUsePreviousExerciseLastDropSetRestTime())
        #expect(FitLogIntentBridge.consumePendingUsePreviousExerciseLastDropSetRestTime() == false)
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

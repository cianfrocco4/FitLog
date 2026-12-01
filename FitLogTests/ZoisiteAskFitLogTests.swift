//
//  ZoisiteAskFitLogTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct ZoisiteAskFitLogTests {

    @Test func focusedLastDropSetRestIgnoresOtherExercisesAndSkipsWarmupAndWorking() {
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
                            restTime: 40,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .warmup
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 10,
                            restTime: 50,
                            timestamp: Date().addingTimeInterval(-10),
                            setType: .dropSet,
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
        let snapshot = ZoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Push A")
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.lastDropSetRestSeconds == 50)
        #expect(snapshot.lastDropSetRestExerciseName == "Incline Press")
        #expect(snapshot.dropSetsLogged == 1)
        #expect(snapshot.canUseLastDropSetRest)
        #expect(ZoisiteAskFitLog.lastDropSetRestTargetSeconds(snapshot: snapshot) == 50)
        #expect(
            ZoisiteAskFitLog.useThisExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Rest now 50 seconds."
        )
        #expect(
            ZoisiteAskFitLog.thisExerciseLastDropSetRestDialog(snapshot: snapshot)
                == "Last drop set rest this exercise was 50 seconds on Incline Press."
        )
        #expect(
            ZoisiteAskFitLog.thisExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == "1 drop set logged on Incline Press."
        )
    }

    @Test func laterDropSetOnAnotherRowDoesNotReplaceFocusedDropSetRest() {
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
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 40,
                            timestamp: Date().addingTimeInterval(-30),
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
                    150,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 10,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ZoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Bench Press")
        #expect(snapshot.lastDropSetRestSeconds == 40)
        #expect(snapshot.lastDropSetRestExerciseName == "Bench Press")
        #expect(snapshot.dropSetsLogged == 1)
        #expect(
            ZoisiteAskFitLog.thisExerciseLastDropSetRestDialog(snapshot: snapshot)
                == "Last drop set rest this exercise was 40 seconds on Bench Press."
        )
        #expect(
            ZoisiteAskFitLog.useThisExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Rest now 40 seconds."
        )
    }

    @Test func focusedWorkingOnlyDoesNotBorrowLastDropSetRestFromAnotherExercise() {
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
                            weight: 185,
                            reps: 8,
                            restTime: 180,
                            timestamp: Date().addingTimeInterval(-90),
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
                    120,
                    nil,
                    [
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
        let snapshot = ZoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.lastDropSetRestSeconds == nil)
        #expect(snapshot.dropSetsLogged == 0)
        #expect(snapshot.canUseLastDropSetRest == false)
        #expect(
            ZoisiteAskFitLog.useThisExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == ZoisiteAskFitLog.noDropSetRestDialog
        )
        #expect(
            ZoisiteAskFitLog.thisExerciseLastDropSetRestDialog(snapshot: snapshot)
                == ZoisiteAskFitLog.noDropSetRestDialog
        )
        #expect(
            ZoisiteAskFitLog.thisExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == ZoisiteAskFitLog.noDropSetsDialog
        )
    }

    @Test func laterDropSetRestOnFocusedRowBeatsEarlierOnSameRow() {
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
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 10,
                            restTime: 60,
                            timestamp: Date().addingTimeInterval(-30),
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 125,
                            reps: 10,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 105, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ZoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastDropSetRestSeconds == 90)
        #expect(snapshot.dropSetsLogged == 2)
        #expect(
            ZoisiteAskFitLog.thisExerciseLastDropSetRestDialog(snapshot: snapshot)
                == "Last drop set rest this exercise was 1 minute, 30 seconds on Incline Press."
        )
        #expect(
            ZoisiteAskFitLog.thisExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == "2 drop sets logged on Incline Press."
        )
    }

    @Test func dropSegmentsOnWorkingTypedSetStillCountAsADropSet() {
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
                            weight: 135,
                            reps: 10,
                            restTime: 55,
                            timestamp: Date(),
                            setType: .working,
                            dropSegments: [DropSetSegment(weight: 115, reps: 8)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ZoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastDropSetRestSeconds == 55)
        #expect(snapshot.dropSetsLogged == 1)
        #expect(snapshot.canUseLastDropSetRest)
        #expect(
            ZoisiteAskFitLog.thisExerciseLastDropSetRestDialog(snapshot: snapshot)
                == "Last drop set rest this exercise was 55 seconds on Incline Press."
        )
    }

    @Test func focusedCardioDoesNotInventDropSetRestOrDropSets() {
        let zone2Id = UUID()
        let live = session(
            name: "Zone 2",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [zone2Id],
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
                )
            ]
        )
        let now = Date()
        let snapshot = ZoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Zone 2")
        #expect(snapshot.lastDropSetRestSeconds == nil)
        #expect(snapshot.dropSetsLogged == 0)
        #expect(snapshot.canUseLastDropSetRest == false)
        #expect(
            ZoisiteAskFitLog.useThisExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == ZoisiteAskFitLog.noDropSetRestDialog
        )
        #expect(
            ZoisiteAskFitLog.thisExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == ZoisiteAskFitLog.noDropSetsDialog
        )
    }

    @Test func idleAndExpiredRestDoNotInventAStart() {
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
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 10,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let idle = ZoisiteAskFitLog.querySnapshot(inProgress: live, restEndsAt: nil, now: now)
        #expect(idle.canUseLastDropSetRest == false)
        #expect(
            ZoisiteAskFitLog.useThisExerciseLastDropSetRestDialog(snapshot: idle, now: now)
                == ZoisiteAskFitLog.noRestTimerDialog
        )
        #expect(
            ZoisiteAskFitLog.thisExerciseLastDropSetRestDialog(snapshot: idle)
                == "Last drop set rest this exercise was 1 minute, 30 seconds on Incline Press."
        )
        #expect(
            ZoisiteAskFitLog.thisExerciseDropSetsLoggedDialog(snapshot: idle)
                == "1 drop set logged on Incline Press."
        )

        let expired = ZoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(-5),
            now: now
        )
        #expect(expired.canUseLastDropSetRest == false)
        #expect(
            ZoisiteAskFitLog.useThisExerciseLastDropSetRestDialog(snapshot: expired, now: now)
                == ZoisiteAskFitLog.noRestTimerDialog
        )
    }

    @Test func remainingOneSecondCanUseFocusedLastDropSetRestWithoutStartingRest() {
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
                            weight: 135,
                            reps: 10,
                            restTime: 210,
                            timestamp: Date(),
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ZoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(1),
            now: now
        )
        #expect(snapshot.canUseLastDropSetRest)
        #expect(ZoisiteAskFitLog.lastDropSetRestTargetSeconds(snapshot: snapshot) == 210)
        #expect(
            ZoisiteAskFitLog.useThisExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Rest now 3 minutes, 30 seconds."
        )
    }

    @Test func dropSetRestAboveCapStopsAtTenMinutesAndDoesNotSkip() {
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
                            weight: 135,
                            reps: 10,
                            restTime: 900,
                            timestamp: Date(),
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ZoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastDropSetRestSeconds == 900)
        #expect(ZoisiteAskFitLog.lastDropSetRestTargetSeconds(snapshot: snapshot) == 600)
        #expect(
            ZoisiteAskFitLog.useThisExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Rest now 10 minutes."
        )
        #expect(snapshot.canUseLastDropSetRest)
    }

    @Test func zeroDropSetRestSkipsThatSetForRestButStillCountsTheSet() {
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
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 10,
                            restTime: 60,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 125,
                            reps: 10,
                            restTime: 0,
                            timestamp: Date(),
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 105, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ZoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastDropSetRestSeconds == 60)
        #expect(snapshot.dropSetsLogged == 2)
        #expect(ZoisiteAskFitLog.lastDropSetRestTargetSeconds(snapshot: snapshot) == 60)
        #expect(
            ZoisiteAskFitLog.useThisExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute."
        )
        #expect(
            ZoisiteAskFitLog.thisExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == "2 drop sets logged on Incline Press."
        )
    }

    @Test func finishedAndMissingSessionsStayQuiet() {
        let inclineId = UUID()
        let finished = session(
            name: "Push A",
            endedAt: Date(),
            duration: 600,
            activeExerciseIds: [inclineId],
            completedExerciseIds: [inclineId],
            exercises: [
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
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 115, reps: 8)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let finishedSnapshot = ZoisiteAskFitLog.querySnapshot(
            inProgress: finished,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(finishedSnapshot.inProgressWorkoutName == nil)
        #expect(finishedSnapshot.canUseLastDropSetRest == false)
        #expect(
            ZoisiteAskFitLog.useThisExerciseLastDropSetRestDialog(snapshot: finishedSnapshot, now: now)
                == ZoisiteAskFitLog.noInProgressDialog
        )
        #expect(
            ZoisiteAskFitLog.thisExerciseLastDropSetRestDialog(snapshot: finishedSnapshot)
                == ZoisiteAskFitLog.noInProgressDialog
        )
        #expect(
            ZoisiteAskFitLog.thisExerciseDropSetsLoggedDialog(snapshot: finishedSnapshot)
                == ZoisiteAskFitLog.noInProgressDialog
        )

        let missing = ZoisiteAskFitLog.querySnapshot(inProgress: nil, restEndsAt: nil)
        #expect(
            ZoisiteAskFitLog.thisExerciseDropSetsLoggedDialog(snapshot: missing)
                == ZoisiteAskFitLog.noInProgressDialog
        )
    }

    @Test func noExerciseInFocusStaysQuiet() {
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
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 10,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ZoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == nil)
        #expect(snapshot.canUseLastDropSetRest == false)
        #expect(
            ZoisiteAskFitLog.useThisExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == ZoisiteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            ZoisiteAskFitLog.thisExerciseLastDropSetRestDialog(snapshot: snapshot)
                == ZoisiteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            ZoisiteAskFitLog.thisExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == ZoisiteAskFitLog.noExerciseInFocusDialog
        )
    }

    @Test func openSlotElsewhereDoesNotMaskFocusedDropSetRest() {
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
        let incline = workoutExercise("Incline Press", inclineId, 4, "10", 90, nil)
        let live = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push A", exercises: [incline, openSlot]),
            startTime: Date().addingTimeInterval(-200),
            exerciseLogs: [
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: incline,
                    loggedSets: [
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
                ),
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: openSlot,
                    loggedSets: []
                )
            ],
            activeExerciseIds: [inclineId]
        )
        let now = Date()
        let snapshot = ZoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.lastDropSetRestSeconds == 75)
        #expect(snapshot.canUseLastDropSetRest)
        #expect(
            ZoisiteAskFitLog.thisExerciseLastDropSetRestDialog(snapshot: snapshot)
                == "Last drop set rest this exercise was 1 minute, 15 seconds on Incline Press."
        )
        #expect(
            ZoisiteAskFitLog.useThisExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute, 15 seconds."
        )
    }

    @Test func openSlotPlaceholderCannotBecomeATarget() {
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
        let live = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push A", exercises: [openSlot]),
            startTime: Date().addingTimeInterval(-120),
            exerciseLogs: [
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: openSlot,
                    loggedSets: []
                )
            ]
        )
        let now = Date()
        let snapshot = ZoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Push A")
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.focusedIsPlaceholder == false)
        #expect(snapshot.lastDropSetRestSeconds == nil)
        #expect(snapshot.canUseLastDropSetRest == false)
        #expect(
            ZoisiteAskFitLog.thisExerciseLastDropSetRestDialog(snapshot: snapshot)
                == ZoisiteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            ZoisiteAskFitLog.useThisExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == ZoisiteAskFitLog.noExerciseInFocusDialog
        )
    }

    @Test func warmupAndWorkingOnlyDoNotInventDropSetRest() {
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
                )
            ]
        )
        let now = Date()
        let snapshot = ZoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastDropSetRestSeconds == nil)
        #expect(snapshot.dropSetsLogged == 0)
        #expect(snapshot.canUseLastDropSetRest == false)
        #expect(
            ZoisiteAskFitLog.thisExerciseLastDropSetRestDialog(snapshot: snapshot)
                == ZoisiteAskFitLog.noDropSetRestDialog
        )
        #expect(
            ZoisiteAskFitLog.useThisExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == ZoisiteAskFitLog.noDropSetRestDialog
        )
        #expect(
            ZoisiteAskFitLog.thisExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == ZoisiteAskFitLog.noDropSetsDialog
        )
    }

    @Test func dropSetRestStillAppliesWhenLaterRowsAreIncomplete() {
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
        let snapshot = ZoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.isReadyToFinish == false)
        #expect(snapshot.canUseLastDropSetRest)
        #expect(snapshot.dropSetsLogged == 1)
        #expect(
            ZoisiteAskFitLog.thisExerciseDropSetsLoggedDialog(snapshot: snapshot)
                == "1 drop set logged on Bench Press."
        )
        #expect(
            ZoisiteAskFitLog.useThisExerciseLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Rest now 45 seconds."
        )
    }

    @Test func zoisiteSessionSnapshotRoundTripsThroughIntentBridge() {
        let original = FitLogIntentBridge.ZoisiteSessionSnapshot(
            inProgressWorkoutName: "Push A",
            focusedExerciseName: "Incline Press",
            focusedIsIncomplete: true,
            focusedIsPlaceholder: false,
            lastDropSetRestSeconds: 40,
            lastDropSetRestExerciseName: "Incline Press",
            dropSetsLogged: 2,
            canUseLastDropSetRest: true,
            restEndsAtEpoch: 1_700_000_090,
            hasOpenPlaceholder: false,
            isReadyToFinish: false
        )
        FitLogIntentBridge.publishZoisiteSessionSnapshot(original)
        let loaded = FitLogIntentBridge.loadZoisiteSessionSnapshot()
        #expect(loaded == original)

        let restEnds = Date(timeIntervalSince1970: Date().timeIntervalSince1970 + 45)
        FitLogIntentBridge.publishZoisiteRestEndsAt(restEnds)
        let loadedRest = FitLogIntentBridge.loadZoisiteRestEndsAt()
        #expect(loadedRest != nil)
        #expect(ZoisiteAskFitLog.remainingRestSeconds(restEndsAt: loadedRest) != nil)

        FitLogIntentBridge.publishZoisiteRestEndsAt(Date().addingTimeInterval(-5))
        #expect(FitLogIntentBridge.loadZoisiteRestEndsAt() == nil)

        FitLogIntentBridge.queueUseThisExerciseLastDropSetRestTime()
        #expect(FitLogIntentBridge.consumePendingUseThisExerciseLastDropSetRestTime())
        #expect(FitLogIntentBridge.consumePendingUseThisExerciseLastDropSetRestTime() == false)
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

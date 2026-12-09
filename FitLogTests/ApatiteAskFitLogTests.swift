//
//  ApatiteAskFitLogTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct ApatiteAskFitLogTests {

    @Test func focusedLastAmrapRestIgnoresOtherExercisesAndSkipsWarmupWorkingAndDropSet() {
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
                            setType: .amrap,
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
                            setType: .amrap,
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
        let snapshot = ApatiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Push A")
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.lastAmrapRestSeconds == 50)
        #expect(snapshot.lastAmrapRestExerciseName == "Incline Press")
        #expect(snapshot.amrapSetsLogged == 1)
        #expect(snapshot.canUseLastAmrapRest)
        #expect(ApatiteAskFitLog.lastAmrapRestTargetSeconds(snapshot: snapshot) == 50)
        #expect(
            ApatiteAskFitLog.useThisExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Rest now 50 seconds."
        )
        #expect(
            ApatiteAskFitLog.thisExerciseLastAmrapRestDialog(snapshot: snapshot)
                == "Last AMRAP rest this exercise was 50 seconds on Incline Press."
        )
        #expect(
            ApatiteAskFitLog.thisExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == "1 AMRAP set logged on Incline Press."
        )
    }

    @Test func laterAmrapOnAnotherRowDoesNotReplaceFocusedAmrapRest() {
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
                    150,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 10,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .amrap,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ApatiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Bench Press")
        #expect(snapshot.lastAmrapRestSeconds == 40)
        #expect(snapshot.lastAmrapRestExerciseName == "Bench Press")
        #expect(snapshot.amrapSetsLogged == 1)
        #expect(
            ApatiteAskFitLog.thisExerciseLastAmrapRestDialog(snapshot: snapshot)
                == "Last AMRAP rest this exercise was 40 seconds on Bench Press."
        )
        #expect(
            ApatiteAskFitLog.useThisExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Rest now 40 seconds."
        )
    }

    @Test func focusedWorkingOnlyDoesNotBorrowLastAmrapRestFromAnotherExercise() {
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
        let snapshot = ApatiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.lastAmrapRestSeconds == nil)
        #expect(snapshot.amrapSetsLogged == 0)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            ApatiteAskFitLog.useThisExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == ApatiteAskFitLog.noAmrapRestDialog
        )
        #expect(
            ApatiteAskFitLog.thisExerciseLastAmrapRestDialog(snapshot: snapshot)
                == ApatiteAskFitLog.noAmrapRestDialog
        )
        #expect(
            ApatiteAskFitLog.thisExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == ApatiteAskFitLog.noAmrapSetsDialog
        )
    }

    @Test func laterAmrapRestOnFocusedRowBeatsEarlierOnSameRow() {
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
                            setType: .amrap,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 125,
                            reps: 10,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .amrap,
                            dropSegments: [DropSetSegment(weight: 105, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ApatiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastAmrapRestSeconds == 90)
        #expect(snapshot.amrapSetsLogged == 2)
        #expect(
            ApatiteAskFitLog.thisExerciseLastAmrapRestDialog(snapshot: snapshot)
                == "Last AMRAP rest this exercise was 1 minute, 30 seconds on Incline Press."
        )
        #expect(
            ApatiteAskFitLog.thisExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == "2 AMRAP sets logged on Incline Press."
        )
    }

    @Test func dropSetsWorkingFailureAndTimedDoNotCountAsAmrap() {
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
                            timestamp: Date().addingTimeInterval(-30),
                            setType: .working,
                            dropSegments: [DropSetSegment(weight: 115, reps: 8)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 10,
                            restTime: 70,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 115, reps: 8)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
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
        let snapshot = ApatiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastAmrapRestSeconds == nil)
        #expect(snapshot.amrapSetsLogged == 0)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            ApatiteAskFitLog.thisExerciseLastAmrapRestDialog(snapshot: snapshot)
                == ApatiteAskFitLog.noAmrapRestDialog
        )
        #expect(
            ApatiteAskFitLog.thisExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == ApatiteAskFitLog.noAmrapSetsDialog
        )
    }

    @Test func focusedCardioDoesNotInventAmrapRestOrAmrapSets() {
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
                            setType: .amrap,
                            dropSegments: [DropSetSegment(weight: 0, reps: 8)],
                            cardioMetrics: CardioMetrics(durationSec: 45 * 60)
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ApatiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Zone 2")
        #expect(snapshot.lastAmrapRestSeconds == nil)
        #expect(snapshot.amrapSetsLogged == 0)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            ApatiteAskFitLog.useThisExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == ApatiteAskFitLog.noAmrapRestDialog
        )
        #expect(
            ApatiteAskFitLog.thisExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == ApatiteAskFitLog.noAmrapSetsDialog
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
                            setType: .amrap,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let idle = ApatiteAskFitLog.querySnapshot(inProgress: live, restEndsAt: nil, now: now)
        #expect(idle.canUseLastAmrapRest == false)
        #expect(
            ApatiteAskFitLog.useThisExerciseLastAmrapRestDialog(snapshot: idle, now: now)
                == ApatiteAskFitLog.noRestTimerDialog
        )
        #expect(
            ApatiteAskFitLog.thisExerciseLastAmrapRestDialog(snapshot: idle)
                == "Last AMRAP rest this exercise was 1 minute, 30 seconds on Incline Press."
        )
        #expect(
            ApatiteAskFitLog.thisExerciseAmrapSetsLoggedDialog(snapshot: idle)
                == "1 AMRAP set logged on Incline Press."
        )

        let expired = ApatiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(-5),
            now: now
        )
        #expect(expired.canUseLastAmrapRest == false)
        #expect(
            ApatiteAskFitLog.useThisExerciseLastAmrapRestDialog(snapshot: expired, now: now)
                == ApatiteAskFitLog.noRestTimerDialog
        )
    }

    @Test func remainingOneSecondCanUseFocusedLastAmrapRestWithoutStartingRest() {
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
                            setType: .amrap,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ApatiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(1),
            now: now
        )
        #expect(snapshot.canUseLastAmrapRest)
        #expect(ApatiteAskFitLog.lastAmrapRestTargetSeconds(snapshot: snapshot) == 210)
        #expect(
            ApatiteAskFitLog.useThisExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Rest now 3 minutes, 30 seconds."
        )
    }

    @Test func amrapRestAboveCapStopsAtTenMinutesAndDoesNotSkip() {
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
                            setType: .amrap,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ApatiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastAmrapRestSeconds == 900)
        #expect(ApatiteAskFitLog.lastAmrapRestTargetSeconds(snapshot: snapshot) == 600)
        #expect(
            ApatiteAskFitLog.useThisExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Rest now 10 minutes."
        )
        #expect(snapshot.canUseLastAmrapRest)
    }

    @Test func zeroAmrapRestSkipsThatSetForRestButStillCountsTheSet() {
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
                            setType: .amrap,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 125,
                            reps: 10,
                            restTime: 0,
                            timestamp: Date(),
                            setType: .amrap,
                            dropSegments: [DropSetSegment(weight: 105, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ApatiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastAmrapRestSeconds == 60)
        #expect(snapshot.amrapSetsLogged == 2)
        #expect(ApatiteAskFitLog.lastAmrapRestTargetSeconds(snapshot: snapshot) == 60)
        #expect(
            ApatiteAskFitLog.useThisExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute."
        )
        #expect(
            ApatiteAskFitLog.thisExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == "2 AMRAP sets logged on Incline Press."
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
                            setType: .amrap,
                            dropSegments: [DropSetSegment(weight: 115, reps: 8)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let finishedSnapshot = ApatiteAskFitLog.querySnapshot(
            inProgress: finished,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(finishedSnapshot.inProgressWorkoutName == nil)
        #expect(finishedSnapshot.canUseLastAmrapRest == false)
        #expect(
            ApatiteAskFitLog.useThisExerciseLastAmrapRestDialog(snapshot: finishedSnapshot, now: now)
                == ApatiteAskFitLog.noInProgressDialog
        )
        #expect(
            ApatiteAskFitLog.thisExerciseLastAmrapRestDialog(snapshot: finishedSnapshot)
                == ApatiteAskFitLog.noInProgressDialog
        )
        #expect(
            ApatiteAskFitLog.thisExerciseAmrapSetsLoggedDialog(snapshot: finishedSnapshot)
                == ApatiteAskFitLog.noInProgressDialog
        )

        let missing = ApatiteAskFitLog.querySnapshot(inProgress: nil, restEndsAt: nil)
        #expect(
            ApatiteAskFitLog.thisExerciseAmrapSetsLoggedDialog(snapshot: missing)
                == ApatiteAskFitLog.noInProgressDialog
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
                            setType: .amrap,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ApatiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == nil)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            ApatiteAskFitLog.useThisExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == ApatiteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            ApatiteAskFitLog.thisExerciseLastAmrapRestDialog(snapshot: snapshot)
                == ApatiteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            ApatiteAskFitLog.thisExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == ApatiteAskFitLog.noExerciseInFocusDialog
        )
    }

    @Test func openSlotElsewhereDoesNotMaskFocusedAmrapRest() {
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
                            setType: .amrap,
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
        let snapshot = ApatiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.lastAmrapRestSeconds == 75)
        #expect(snapshot.canUseLastAmrapRest)
        #expect(
            ApatiteAskFitLog.thisExerciseLastAmrapRestDialog(snapshot: snapshot)
                == "Last AMRAP rest this exercise was 1 minute, 15 seconds on Incline Press."
        )
        #expect(
            ApatiteAskFitLog.useThisExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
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
        let snapshot = ApatiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Push A")
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.focusedIsPlaceholder == false)
        #expect(snapshot.lastAmrapRestSeconds == nil)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            ApatiteAskFitLog.thisExerciseLastAmrapRestDialog(snapshot: snapshot)
                == ApatiteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            ApatiteAskFitLog.useThisExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == ApatiteAskFitLog.noExerciseInFocusDialog
        )
    }

    @Test func warmupWorkingDropSetAndFailureDoNotInventAmrapRest() {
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
                            timestamp: Date().addingTimeInterval(-10),
                            setType: .working
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 120,
                            timestamp: Date().addingTimeInterval(1),
                            setType: .failure
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ApatiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastAmrapRestSeconds == nil)
        #expect(snapshot.amrapSetsLogged == 0)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            ApatiteAskFitLog.thisExerciseLastAmrapRestDialog(snapshot: snapshot)
                == ApatiteAskFitLog.noAmrapRestDialog
        )
        #expect(
            ApatiteAskFitLog.useThisExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == ApatiteAskFitLog.noAmrapRestDialog
        )
        #expect(
            ApatiteAskFitLog.thisExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == ApatiteAskFitLog.noAmrapSetsDialog
        )
    }

    @Test func amrapRestStillAppliesWhenLaterRowsAreIncomplete() {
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
        let snapshot = ApatiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.isReadyToFinish == false)
        #expect(snapshot.canUseLastAmrapRest)
        #expect(snapshot.amrapSetsLogged == 1)
        #expect(
            ApatiteAskFitLog.thisExerciseAmrapSetsLoggedDialog(snapshot: snapshot)
                == "1 AMRAP set logged on Bench Press."
        )
        #expect(
            ApatiteAskFitLog.useThisExerciseLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Rest now 45 seconds."
        )
    }

    @Test func apatiteSessionSnapshotRoundTripsThroughIntentBridge() {
        let original = FitLogIntentBridge.ApatiteSessionSnapshot(
            inProgressWorkoutName: "Push A",
            focusedExerciseName: "Incline Press",
            focusedIsIncomplete: true,
            focusedIsPlaceholder: false,
            lastAmrapRestSeconds: 40,
            lastAmrapRestExerciseName: "Incline Press",
            amrapSetsLogged: 2,
            canUseLastAmrapRest: true,
            restEndsAtEpoch: 1_700_000_090,
            hasOpenPlaceholder: false,
            isReadyToFinish: false
        )
        FitLogIntentBridge.publishApatiteSessionSnapshot(original)
        let loaded = FitLogIntentBridge.loadApatiteSessionSnapshot()
        #expect(loaded == original)

        let restEnds = Date(timeIntervalSince1970: Date().timeIntervalSince1970 + 45)
        FitLogIntentBridge.publishApatiteRestEndsAt(restEnds)
        let loadedRest = FitLogIntentBridge.loadApatiteRestEndsAt()
        #expect(loadedRest != nil)
        #expect(ApatiteAskFitLog.remainingRestSeconds(restEndsAt: loadedRest) != nil)

        FitLogIntentBridge.publishApatiteRestEndsAt(Date().addingTimeInterval(-5))
        #expect(FitLogIntentBridge.loadApatiteRestEndsAt() == nil)

        FitLogIntentBridge.queueUseThisExerciseLastAmrapRestTime()
        #expect(FitLogIntentBridge.consumePendingUseThisExerciseLastAmrapRestTime())
        #expect(FitLogIntentBridge.consumePendingUseThisExerciseLastAmrapRestTime() == false)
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

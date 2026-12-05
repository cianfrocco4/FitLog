//
//  PyriteAskFitLogTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct PyriteAskFitLogTests {

    @Test func focusedLastFailureRestIgnoresOtherExercisesAndSkipsWarmupWorkingAndDropSet() {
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
                            setType: .failure,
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
                            setType: .failure,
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
        let snapshot = PyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Push A")
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.lastFailureRestSeconds == 50)
        #expect(snapshot.lastFailureRestExerciseName == "Incline Press")
        #expect(snapshot.failureSetsLogged == 1)
        #expect(snapshot.canUseLastFailureRest)
        #expect(PyriteAskFitLog.lastFailureRestTargetSeconds(snapshot: snapshot) == 50)
        #expect(
            PyriteAskFitLog.useThisExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Rest now 50 seconds."
        )
        #expect(
            PyriteAskFitLog.thisExerciseLastFailureRestDialog(snapshot: snapshot)
                == "Last failure rest this exercise was 50 seconds on Incline Press."
        )
        #expect(
            PyriteAskFitLog.thisExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == "1 failure set logged on Incline Press."
        )
    }

    @Test func laterFailureOnAnotherRowDoesNotReplaceFocusedFailureRest() {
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
                    150,
                    nil,
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 10,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = PyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Bench Press")
        #expect(snapshot.lastFailureRestSeconds == 40)
        #expect(snapshot.lastFailureRestExerciseName == "Bench Press")
        #expect(snapshot.failureSetsLogged == 1)
        #expect(
            PyriteAskFitLog.thisExerciseLastFailureRestDialog(snapshot: snapshot)
                == "Last failure rest this exercise was 40 seconds on Bench Press."
        )
        #expect(
            PyriteAskFitLog.useThisExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Rest now 40 seconds."
        )
    }

    @Test func focusedWorkingOnlyDoesNotBorrowLastFailureRestFromAnotherExercise() {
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
        let snapshot = PyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.lastFailureRestSeconds == nil)
        #expect(snapshot.failureSetsLogged == 0)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            PyriteAskFitLog.useThisExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == PyriteAskFitLog.noFailureRestDialog
        )
        #expect(
            PyriteAskFitLog.thisExerciseLastFailureRestDialog(snapshot: snapshot)
                == PyriteAskFitLog.noFailureRestDialog
        )
        #expect(
            PyriteAskFitLog.thisExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == PyriteAskFitLog.noFailureSetsDialog
        )
    }

    @Test func laterFailureRestOnFocusedRowBeatsEarlierOnSameRow() {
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
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 125,
                            reps: 10,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 105, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = PyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastFailureRestSeconds == 90)
        #expect(snapshot.failureSetsLogged == 2)
        #expect(
            PyriteAskFitLog.thisExerciseLastFailureRestDialog(snapshot: snapshot)
                == "Last failure rest this exercise was 1 minute, 30 seconds on Incline Press."
        )
        #expect(
            PyriteAskFitLog.thisExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == "2 failure sets logged on Incline Press."
        )
    }

    @Test func dropSetsWorkingAmrapAndTimedDoNotCountAsFailure() {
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
        let snapshot = PyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastFailureRestSeconds == nil)
        #expect(snapshot.failureSetsLogged == 0)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            PyriteAskFitLog.thisExerciseLastFailureRestDialog(snapshot: snapshot)
                == PyriteAskFitLog.noFailureRestDialog
        )
        #expect(
            PyriteAskFitLog.thisExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == PyriteAskFitLog.noFailureSetsDialog
        )
    }

    @Test func focusedCardioDoesNotInventFailureRestOrFailureSets() {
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
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 0, reps: 8)],
                            cardioMetrics: CardioMetrics(durationSec: 45 * 60)
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = PyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Zone 2")
        #expect(snapshot.lastFailureRestSeconds == nil)
        #expect(snapshot.failureSetsLogged == 0)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            PyriteAskFitLog.useThisExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == PyriteAskFitLog.noFailureRestDialog
        )
        #expect(
            PyriteAskFitLog.thisExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == PyriteAskFitLog.noFailureSetsDialog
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
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let idle = PyriteAskFitLog.querySnapshot(inProgress: live, restEndsAt: nil, now: now)
        #expect(idle.canUseLastFailureRest == false)
        #expect(
            PyriteAskFitLog.useThisExerciseLastFailureRestDialog(snapshot: idle, now: now)
                == PyriteAskFitLog.noRestTimerDialog
        )
        #expect(
            PyriteAskFitLog.thisExerciseLastFailureRestDialog(snapshot: idle)
                == "Last failure rest this exercise was 1 minute, 30 seconds on Incline Press."
        )
        #expect(
            PyriteAskFitLog.thisExerciseFailureSetsLoggedDialog(snapshot: idle)
                == "1 failure set logged on Incline Press."
        )

        let expired = PyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(-5),
            now: now
        )
        #expect(expired.canUseLastFailureRest == false)
        #expect(
            PyriteAskFitLog.useThisExerciseLastFailureRestDialog(snapshot: expired, now: now)
                == PyriteAskFitLog.noRestTimerDialog
        )
    }

    @Test func remainingOneSecondCanUseFocusedLastFailureRestWithoutStartingRest() {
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
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = PyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(1),
            now: now
        )
        #expect(snapshot.canUseLastFailureRest)
        #expect(PyriteAskFitLog.lastFailureRestTargetSeconds(snapshot: snapshot) == 210)
        #expect(
            PyriteAskFitLog.useThisExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Rest now 3 minutes, 30 seconds."
        )
    }

    @Test func failureRestAboveCapStopsAtTenMinutesAndDoesNotSkip() {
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
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = PyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastFailureRestSeconds == 900)
        #expect(PyriteAskFitLog.lastFailureRestTargetSeconds(snapshot: snapshot) == 600)
        #expect(
            PyriteAskFitLog.useThisExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Rest now 10 minutes."
        )
        #expect(snapshot.canUseLastFailureRest)
    }

    @Test func zeroFailureRestSkipsThatSetForRestButStillCountsTheSet() {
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
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 125,
                            reps: 10,
                            restTime: 0,
                            timestamp: Date(),
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 105, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = PyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastFailureRestSeconds == 60)
        #expect(snapshot.failureSetsLogged == 2)
        #expect(PyriteAskFitLog.lastFailureRestTargetSeconds(snapshot: snapshot) == 60)
        #expect(
            PyriteAskFitLog.useThisExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute."
        )
        #expect(
            PyriteAskFitLog.thisExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == "2 failure sets logged on Incline Press."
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
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 115, reps: 8)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let finishedSnapshot = PyriteAskFitLog.querySnapshot(
            inProgress: finished,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(finishedSnapshot.inProgressWorkoutName == nil)
        #expect(finishedSnapshot.canUseLastFailureRest == false)
        #expect(
            PyriteAskFitLog.useThisExerciseLastFailureRestDialog(snapshot: finishedSnapshot, now: now)
                == PyriteAskFitLog.noInProgressDialog
        )
        #expect(
            PyriteAskFitLog.thisExerciseLastFailureRestDialog(snapshot: finishedSnapshot)
                == PyriteAskFitLog.noInProgressDialog
        )
        #expect(
            PyriteAskFitLog.thisExerciseFailureSetsLoggedDialog(snapshot: finishedSnapshot)
                == PyriteAskFitLog.noInProgressDialog
        )

        let missing = PyriteAskFitLog.querySnapshot(inProgress: nil, restEndsAt: nil)
        #expect(
            PyriteAskFitLog.thisExerciseFailureSetsLoggedDialog(snapshot: missing)
                == PyriteAskFitLog.noInProgressDialog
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
                            setType: .failure,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = PyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == nil)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            PyriteAskFitLog.useThisExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == PyriteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            PyriteAskFitLog.thisExerciseLastFailureRestDialog(snapshot: snapshot)
                == PyriteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            PyriteAskFitLog.thisExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == PyriteAskFitLog.noExerciseInFocusDialog
        )
    }

    @Test func openSlotElsewhereDoesNotMaskFocusedFailureRest() {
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
                            setType: .failure,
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
        let snapshot = PyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.lastFailureRestSeconds == 75)
        #expect(snapshot.canUseLastFailureRest)
        #expect(
            PyriteAskFitLog.thisExerciseLastFailureRestDialog(snapshot: snapshot)
                == "Last failure rest this exercise was 1 minute, 15 seconds on Incline Press."
        )
        #expect(
            PyriteAskFitLog.useThisExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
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
        let snapshot = PyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Push A")
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.focusedIsPlaceholder == false)
        #expect(snapshot.lastFailureRestSeconds == nil)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            PyriteAskFitLog.thisExerciseLastFailureRestDialog(snapshot: snapshot)
                == PyriteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            PyriteAskFitLog.useThisExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == PyriteAskFitLog.noExerciseInFocusDialog
        )
    }

    @Test func warmupWorkingAndDropSetDoNotInventFailureRest() {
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
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = PyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastFailureRestSeconds == nil)
        #expect(snapshot.failureSetsLogged == 0)
        #expect(snapshot.canUseLastFailureRest == false)
        #expect(
            PyriteAskFitLog.thisExerciseLastFailureRestDialog(snapshot: snapshot)
                == PyriteAskFitLog.noFailureRestDialog
        )
        #expect(
            PyriteAskFitLog.useThisExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == PyriteAskFitLog.noFailureRestDialog
        )
        #expect(
            PyriteAskFitLog.thisExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == PyriteAskFitLog.noFailureSetsDialog
        )
    }

    @Test func failureRestStillAppliesWhenLaterRowsAreIncomplete() {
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
        let snapshot = PyriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.isReadyToFinish == false)
        #expect(snapshot.canUseLastFailureRest)
        #expect(snapshot.failureSetsLogged == 1)
        #expect(
            PyriteAskFitLog.thisExerciseFailureSetsLoggedDialog(snapshot: snapshot)
                == "1 failure set logged on Bench Press."
        )
        #expect(
            PyriteAskFitLog.useThisExerciseLastFailureRestDialog(snapshot: snapshot, now: now)
                == "Rest now 45 seconds."
        )
    }

    @Test func pyriteSessionSnapshotRoundTripsThroughIntentBridge() {
        let original = FitLogIntentBridge.PyriteSessionSnapshot(
            inProgressWorkoutName: "Push A",
            focusedExerciseName: "Incline Press",
            focusedIsIncomplete: true,
            focusedIsPlaceholder: false,
            lastFailureRestSeconds: 40,
            lastFailureRestExerciseName: "Incline Press",
            failureSetsLogged: 2,
            canUseLastFailureRest: true,
            restEndsAtEpoch: 1_700_000_090,
            hasOpenPlaceholder: false,
            isReadyToFinish: false
        )
        FitLogIntentBridge.publishPyriteSessionSnapshot(original)
        let loaded = FitLogIntentBridge.loadPyriteSessionSnapshot()
        #expect(loaded == original)

        let restEnds = Date(timeIntervalSince1970: Date().timeIntervalSince1970 + 45)
        FitLogIntentBridge.publishPyriteRestEndsAt(restEnds)
        let loadedRest = FitLogIntentBridge.loadPyriteRestEndsAt()
        #expect(loadedRest != nil)
        #expect(PyriteAskFitLog.remainingRestSeconds(restEndsAt: loadedRest) != nil)

        FitLogIntentBridge.publishPyriteRestEndsAt(Date().addingTimeInterval(-5))
        #expect(FitLogIntentBridge.loadPyriteRestEndsAt() == nil)

        FitLogIntentBridge.queueUseThisExerciseLastFailureRestTime()
        #expect(FitLogIntentBridge.consumePendingUseThisExerciseLastFailureRestTime())
        #expect(FitLogIntentBridge.consumePendingUseThisExerciseLastFailureRestTime() == false)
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

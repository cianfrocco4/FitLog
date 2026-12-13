//
//  WulfeniteAskFitLogTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct WulfeniteAskFitLogTests {

    @Test func focusedLastTimedRestIgnoresOtherExercisesAndSkipsWarmupWorkingAndDropSet() {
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
                            setType: .timed,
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
        let snapshot = WulfeniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Push A")
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.lastTimedRestSeconds == 50)
        #expect(snapshot.lastTimedRestExerciseName == "Incline Press")
        #expect(snapshot.timedSetsLogged == 1)
        #expect(snapshot.canUseLastTimedRest)
        #expect(WulfeniteAskFitLog.lastTimedRestTargetSeconds(snapshot: snapshot) == 50)
        #expect(
            WulfeniteAskFitLog.useThisExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Rest now 50 seconds."
        )
        #expect(
            WulfeniteAskFitLog.thisExerciseLastTimedRestDialog(snapshot: snapshot)
                == "Last timed rest this exercise was 50 seconds on Incline Press."
        )
        #expect(
            WulfeniteAskFitLog.thisExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == "1 timed set logged on Incline Press."
        )
    }

    @Test func laterTimedOnAnotherRowDoesNotReplaceFocusedTimedRest() {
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
        let snapshot = WulfeniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Bench Press")
        #expect(snapshot.lastTimedRestSeconds == 40)
        #expect(snapshot.lastTimedRestExerciseName == "Bench Press")
        #expect(snapshot.timedSetsLogged == 1)
        #expect(
            WulfeniteAskFitLog.thisExerciseLastTimedRestDialog(snapshot: snapshot)
                == "Last timed rest this exercise was 40 seconds on Bench Press."
        )
        #expect(
            WulfeniteAskFitLog.useThisExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Rest now 40 seconds."
        )
    }

    @Test func focusedWorkingOnlyDoesNotBorrowLastTimedRestFromAnotherExercise() {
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
                            restTime: 75,
                            timestamp: Date(),
                            setType: .working
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = WulfeniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.lastTimedRestSeconds == nil)
        #expect(snapshot.timedSetsLogged == 0)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            WulfeniteAskFitLog.useThisExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == WulfeniteAskFitLog.noTimedRestDialog
        )
        #expect(
            WulfeniteAskFitLog.thisExerciseLastTimedRestDialog(snapshot: snapshot)
                == WulfeniteAskFitLog.noTimedRestDialog
        )
        #expect(
            WulfeniteAskFitLog.thisExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == WulfeniteAskFitLog.noTimedSetsDialog
        )
    }

    @Test func laterTimedRestOnFocusedRowBeatsEarlierOnSameRow() {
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
        let snapshot = WulfeniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastTimedRestSeconds == 90)
        #expect(snapshot.timedSetsLogged == 2)
        #expect(
            WulfeniteAskFitLog.thisExerciseLastTimedRestDialog(snapshot: snapshot)
                == "Last timed rest this exercise was 1 minute, 30 seconds on Incline Press."
        )
        #expect(
            WulfeniteAskFitLog.thisExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == "2 timed sets logged on Incline Press."
        )
    }

    @Test func dropSetsWorkingFailureAndAmrapDoNotCountAsTimed() {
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
                            setType: .amrap
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = WulfeniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastTimedRestSeconds == nil)
        #expect(snapshot.timedSetsLogged == 0)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            WulfeniteAskFitLog.thisExerciseLastTimedRestDialog(snapshot: snapshot)
                == WulfeniteAskFitLog.noTimedRestDialog
        )
        #expect(
            WulfeniteAskFitLog.thisExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == WulfeniteAskFitLog.noTimedSetsDialog
        )
    }

    @Test func focusedCardioDoesNotInventTimedRestOrTimedSets() {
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
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 0, reps: 8)],
                            cardioMetrics: CardioMetrics(durationSec: 45 * 60)
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = WulfeniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Zone 2")
        #expect(snapshot.lastTimedRestSeconds == nil)
        #expect(snapshot.timedSetsLogged == 0)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            WulfeniteAskFitLog.useThisExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == WulfeniteAskFitLog.noTimedRestDialog
        )
        #expect(
            WulfeniteAskFitLog.thisExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == WulfeniteAskFitLog.noTimedSetsDialog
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
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let idle = WulfeniteAskFitLog.querySnapshot(inProgress: live, restEndsAt: nil, now: now)
        #expect(idle.canUseLastTimedRest == false)
        #expect(
            WulfeniteAskFitLog.useThisExerciseLastTimedRestDialog(snapshot: idle, now: now)
                == WulfeniteAskFitLog.noRestTimerDialog
        )
        #expect(
            WulfeniteAskFitLog.thisExerciseLastTimedRestDialog(snapshot: idle)
                == "Last timed rest this exercise was 1 minute, 30 seconds on Incline Press."
        )
        #expect(
            WulfeniteAskFitLog.thisExerciseTimedSetsLoggedDialog(snapshot: idle)
                == "1 timed set logged on Incline Press."
        )

        let expired = WulfeniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(-5),
            now: now
        )
        #expect(expired.canUseLastTimedRest == false)
        #expect(
            WulfeniteAskFitLog.useThisExerciseLastTimedRestDialog(snapshot: expired, now: now)
                == WulfeniteAskFitLog.noRestTimerDialog
        )
    }

    @Test func remainingOneSecondCanUseFocusedLastTimedRestWithoutStartingRest() {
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
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = WulfeniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(1),
            now: now
        )
        #expect(snapshot.canUseLastTimedRest)
        #expect(WulfeniteAskFitLog.lastTimedRestTargetSeconds(snapshot: snapshot) == 210)
        #expect(
            WulfeniteAskFitLog.useThisExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Rest now 3 minutes, 30 seconds."
        )
    }

    @Test func timedRestAboveCapStopsAtTenMinutesAndDoesNotSkip() {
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
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = WulfeniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastTimedRestSeconds == 900)
        #expect(WulfeniteAskFitLog.lastTimedRestTargetSeconds(snapshot: snapshot) == 600)
        #expect(
            WulfeniteAskFitLog.useThisExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Rest now 10 minutes."
        )
        #expect(snapshot.canUseLastTimedRest)
    }

    @Test func zeroTimedRestSkipsThatSetForRestButStillCountsTheSet() {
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
        let snapshot = WulfeniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastTimedRestSeconds == 60)
        #expect(snapshot.timedSetsLogged == 2)
        #expect(WulfeniteAskFitLog.lastTimedRestTargetSeconds(snapshot: snapshot) == 60)
        #expect(
            WulfeniteAskFitLog.useThisExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute."
        )
        #expect(
            WulfeniteAskFitLog.thisExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == "2 timed sets logged on Incline Press."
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
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 115, reps: 8)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let finishedSnapshot = WulfeniteAskFitLog.querySnapshot(
            inProgress: finished,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(finishedSnapshot.inProgressWorkoutName == nil)
        #expect(finishedSnapshot.canUseLastTimedRest == false)
        #expect(
            WulfeniteAskFitLog.useThisExerciseLastTimedRestDialog(snapshot: finishedSnapshot, now: now)
                == WulfeniteAskFitLog.noInProgressDialog
        )
        #expect(
            WulfeniteAskFitLog.thisExerciseLastTimedRestDialog(snapshot: finishedSnapshot)
                == WulfeniteAskFitLog.noInProgressDialog
        )
        #expect(
            WulfeniteAskFitLog.thisExerciseTimedSetsLoggedDialog(snapshot: finishedSnapshot)
                == WulfeniteAskFitLog.noInProgressDialog
        )

        let missing = WulfeniteAskFitLog.querySnapshot(inProgress: nil, restEndsAt: nil)
        #expect(
            WulfeniteAskFitLog.thisExerciseTimedSetsLoggedDialog(snapshot: missing)
                == WulfeniteAskFitLog.noInProgressDialog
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
                            setType: .timed,
                            dropSegments: [DropSetSegment(weight: 115, reps: 10)]
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = WulfeniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == nil)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            WulfeniteAskFitLog.useThisExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == WulfeniteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            WulfeniteAskFitLog.thisExerciseLastTimedRestDialog(snapshot: snapshot)
                == WulfeniteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            WulfeniteAskFitLog.thisExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == WulfeniteAskFitLog.noExerciseInFocusDialog
        )
    }

    @Test func openSlotElsewhereDoesNotMaskFocusedTimedRest() {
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
                            setType: .timed,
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
        let snapshot = WulfeniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.lastTimedRestSeconds == 75)
        #expect(snapshot.canUseLastTimedRest)
        #expect(
            WulfeniteAskFitLog.thisExerciseLastTimedRestDialog(snapshot: snapshot)
                == "Last timed rest this exercise was 1 minute, 15 seconds on Incline Press."
        )
        #expect(
            WulfeniteAskFitLog.useThisExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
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
        let snapshot = WulfeniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Push A")
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.focusedIsPlaceholder == false)
        #expect(snapshot.lastTimedRestSeconds == nil)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            WulfeniteAskFitLog.thisExerciseLastTimedRestDialog(snapshot: snapshot)
                == WulfeniteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            WulfeniteAskFitLog.useThisExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == WulfeniteAskFitLog.noExerciseInFocusDialog
        )
    }

    @Test func warmupWorkingDropSetAndFailureDoNotInventTimedRest() {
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
        let snapshot = WulfeniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastTimedRestSeconds == nil)
        #expect(snapshot.timedSetsLogged == 0)
        #expect(snapshot.canUseLastTimedRest == false)
        #expect(
            WulfeniteAskFitLog.thisExerciseLastTimedRestDialog(snapshot: snapshot)
                == WulfeniteAskFitLog.noTimedRestDialog
        )
        #expect(
            WulfeniteAskFitLog.useThisExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == WulfeniteAskFitLog.noTimedRestDialog
        )
        #expect(
            WulfeniteAskFitLog.thisExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == WulfeniteAskFitLog.noTimedSetsDialog
        )
    }

    @Test func timedRestStillAppliesWhenLaterRowsAreIncomplete() {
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
                            setType: .timed,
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
        let snapshot = WulfeniteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.isReadyToFinish == false)
        #expect(snapshot.canUseLastTimedRest)
        #expect(snapshot.timedSetsLogged == 1)
        #expect(
            WulfeniteAskFitLog.thisExerciseTimedSetsLoggedDialog(snapshot: snapshot)
                == "1 timed set logged on Bench Press."
        )
        #expect(
            WulfeniteAskFitLog.useThisExerciseLastTimedRestDialog(snapshot: snapshot, now: now)
                == "Rest now 45 seconds."
        )
    }

    @Test func wulfeniteSessionSnapshotRoundTripsThroughIntentBridge() {
        let original = FitLogIntentBridge.WulfeniteSessionSnapshot(
            inProgressWorkoutName: "Push A",
            focusedExerciseName: "Incline Press",
            focusedIsIncomplete: true,
            focusedIsPlaceholder: false,
            lastTimedRestSeconds: 40,
            lastTimedRestExerciseName: "Incline Press",
            timedSetsLogged: 2,
            canUseLastTimedRest: true,
            restEndsAtEpoch: 1_700_000_090,
            hasOpenPlaceholder: false,
            isReadyToFinish: false
        )
        FitLogIntentBridge.publishWulfeniteSessionSnapshot(original)
        let loaded = FitLogIntentBridge.loadWulfeniteSessionSnapshot()
        #expect(loaded == original)

        let restEnds = Date(timeIntervalSince1970: Date().timeIntervalSince1970 + 45)
        FitLogIntentBridge.publishWulfeniteRestEndsAt(restEnds)
        let loadedRest = FitLogIntentBridge.loadWulfeniteRestEndsAt()
        #expect(loadedRest != nil)
        #expect(WulfeniteAskFitLog.remainingRestSeconds(restEndsAt: loadedRest) != nil)

        FitLogIntentBridge.publishWulfeniteRestEndsAt(Date().addingTimeInterval(-5))
        #expect(FitLogIntentBridge.loadWulfeniteRestEndsAt() == nil)

        FitLogIntentBridge.queueUseThisExerciseLastTimedRestTime()
        #expect(FitLogIntentBridge.consumePendingUseThisExerciseLastTimedRestTime())
        #expect(FitLogIntentBridge.consumePendingUseThisExerciseLastTimedRestTime() == false)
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

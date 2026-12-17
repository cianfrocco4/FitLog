//
//  HuebneriteAskFitLogTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct HuebneriteAskFitLogTests {

    @Test func focusedLastIntervalRestIgnoresOtherExercisesAndSkipsWorkSteadyTimedAndWorking() {
        let runId = UUID()
        let bikeId = UUID()
        let live = session(
            name: "Intervals",
            endedAt: nil,
            duration: 600,
            activeExerciseIds: [bikeId],
            completedExerciseIds: [runId],
            exercises: [
                (
                    "Track Repeats",
                    runId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        intervalRest(durationSec: 180, timestamp: Date().addingTimeInterval(-60)),
                        intervalWork(durationSec: 120, timestamp: Date().addingTimeInterval(-30))
                    ]
                ),
                (
                    "Bike Intervals",
                    bikeId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        intervalWork(durationSec: 40, timestamp: Date().addingTimeInterval(-20)),
                        intervalRest(durationSec: 50, timestamp: Date().addingTimeInterval(-10)),
                        timedHold(restTime: 75, timestamp: Date())
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = HuebneriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Intervals")
        #expect(snapshot.focusedExerciseName == "Bike Intervals")
        #expect(snapshot.lastIntervalRestSeconds == 50)
        #expect(snapshot.lastIntervalRestExerciseName == "Bike Intervals")
        #expect(snapshot.intervalRestSetsLogged == 1)
        #expect(snapshot.canUseLastIntervalRest)
        #expect(HuebneriteAskFitLog.lastIntervalRestTargetSeconds(snapshot: snapshot) == 50)
        #expect(
            HuebneriteAskFitLog.useThisExerciseLastIntervalRestDialog(snapshot: snapshot, now: now)
                == "Rest now 50 seconds."
        )
        #expect(
            HuebneriteAskFitLog.thisExerciseLastIntervalRestDialog(snapshot: snapshot)
                == "Last interval rest this exercise was 50 seconds on Bike Intervals."
        )
        #expect(
            HuebneriteAskFitLog.thisExerciseIntervalRestSetsLoggedDialog(snapshot: snapshot)
                == "1 interval rest set logged on Bike Intervals."
        )
    }

    @Test func laterIntervalRestOnAnotherRowDoesNotReplaceFocusedIntervalRest() {
        let runId = UUID()
        let bikeId = UUID()
        let live = session(
            name: "Intervals",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [runId],
            exercises: [
                (
                    "Track Repeats",
                    runId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        intervalRest(durationSec: 40, timestamp: Date().addingTimeInterval(-30))
                    ]
                ),
                (
                    "Bike Intervals",
                    bikeId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        intervalRest(durationSec: 90, timestamp: Date())
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = HuebneriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Track Repeats")
        #expect(snapshot.lastIntervalRestSeconds == 40)
        #expect(snapshot.lastIntervalRestExerciseName == "Track Repeats")
        #expect(snapshot.intervalRestSetsLogged == 1)
        #expect(
            HuebneriteAskFitLog.thisExerciseLastIntervalRestDialog(snapshot: snapshot)
                == "Last interval rest this exercise was 40 seconds on Track Repeats."
        )
        #expect(
            HuebneriteAskFitLog.useThisExerciseLastIntervalRestDialog(snapshot: snapshot, now: now)
                == "Rest now 40 seconds."
        )
    }

    @Test func focusedIntervalWorkOnlyDoesNotBorrowLastIntervalRestFromAnotherExercise() {
        let runId = UUID()
        let bikeId = UUID()
        let live = session(
            name: "Intervals",
            endedAt: nil,
            duration: 600,
            activeExerciseIds: [bikeId],
            completedExerciseIds: [runId],
            exercises: [
                (
                    "Track Repeats",
                    runId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        intervalRest(durationSec: 180, timestamp: Date().addingTimeInterval(-90))
                    ]
                ),
                (
                    "Bike Intervals",
                    bikeId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        intervalWork(durationSec: 75, timestamp: Date())
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = HuebneriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Bike Intervals")
        #expect(snapshot.lastIntervalRestSeconds == nil)
        #expect(snapshot.intervalRestSetsLogged == 0)
        #expect(snapshot.canUseLastIntervalRest == false)
        #expect(
            HuebneriteAskFitLog.useThisExerciseLastIntervalRestDialog(snapshot: snapshot, now: now)
                == HuebneriteAskFitLog.noIntervalRestDialog
        )
        #expect(
            HuebneriteAskFitLog.thisExerciseLastIntervalRestDialog(snapshot: snapshot)
                == HuebneriteAskFitLog.noIntervalRestDialog
        )
        #expect(
            HuebneriteAskFitLog.thisExerciseIntervalRestSetsLoggedDialog(snapshot: snapshot)
                == HuebneriteAskFitLog.noIntervalRestSetsDialog
        )
    }

    @Test func laterIntervalRestOnFocusedRowBeatsEarlierOnSameRow() {
        let bikeId = UUID()
        let live = session(
            name: "Intervals",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [bikeId],
            exercises: [
                (
                    "Bike Intervals",
                    bikeId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        intervalRest(durationSec: 60, timestamp: Date().addingTimeInterval(-30)),
                        intervalRest(durationSec: 90, timestamp: Date())
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = HuebneriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastIntervalRestSeconds == 90)
        #expect(snapshot.intervalRestSetsLogged == 2)
        #expect(
            HuebneriteAskFitLog.thisExerciseLastIntervalRestDialog(snapshot: snapshot)
                == "Last interval rest this exercise was 1 minute, 30 seconds on Bike Intervals."
        )
        #expect(
            HuebneriteAskFitLog.thisExerciseIntervalRestSetsLoggedDialog(snapshot: snapshot)
                == "2 interval rest sets logged on Bike Intervals."
        )
    }

    @Test func timedWorkingDropSetFailureAmrapAndSteadyStateDoNotCountAsIntervalRest() {
        let bikeId = UUID()
        let live = session(
            name: "Mix",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [bikeId],
            exercises: [
                (
                    "Bike Intervals",
                    bikeId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        timedHold(restTime: 55, timestamp: Date().addingTimeInterval(-40)),
                        working(restTime: 70, timestamp: Date().addingTimeInterval(-30)),
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 10,
                            restTime: 80,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 115, reps: 8)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 12,
                            restTime: 90,
                            timestamp: Date().addingTimeInterval(-10),
                            setType: .failure
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 0,
                            reps: 30,
                            restTime: 90,
                            timestamp: Date().addingTimeInterval(-5),
                            setType: .amrap
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 0,
                            reps: 0,
                            restTime: 0,
                            timestamp: Date(),
                            setType: .steadyState,
                            cardioMetrics: CardioMetrics(durationSec: 120, source: .timer)
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = HuebneriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastIntervalRestSeconds == nil)
        #expect(snapshot.intervalRestSetsLogged == 0)
        #expect(snapshot.canUseLastIntervalRest == false)
        #expect(
            HuebneriteAskFitLog.thisExerciseLastIntervalRestDialog(snapshot: snapshot)
                == HuebneriteAskFitLog.noIntervalRestDialog
        )
        #expect(
            HuebneriteAskFitLog.thisExerciseIntervalRestSetsLoggedDialog(snapshot: snapshot)
                == HuebneriteAskFitLog.noIntervalRestSetsDialog
        )
    }

    @Test func durationPrefersCardioMetricsOverRestTime() {
        let bikeId = UUID()
        let live = session(
            name: "Intervals",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [bikeId],
            exercises: [
                (
                    "Bike Intervals",
                    bikeId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 0,
                            reps: 0,
                            restTime: 15,
                            timestamp: Date(),
                            setType: .intervalRest,
                            cardioMetrics: CardioMetrics(durationSec: 45, source: .timer)
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = HuebneriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastIntervalRestSeconds == 45)
        #expect(HuebneriteAskFitLog.lastIntervalRestTargetSeconds(snapshot: snapshot) == 45)
        #expect(
            HuebneriteAskFitLog.useThisExerciseLastIntervalRestDialog(snapshot: snapshot, now: now)
                == "Rest now 45 seconds."
        )
    }

    @Test func restTimeFallbackWhenIntervalRestHasNoDurationMetrics() {
        let bikeId = UUID()
        let live = session(
            name: "Intervals",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [bikeId],
            exercises: [
                (
                    "Bike Intervals",
                    bikeId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        LoggedSet(
                            id: UUID(),
                            weight: 0,
                            reps: 0,
                            restTime: 75,
                            timestamp: Date(),
                            setType: .intervalRest
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = HuebneriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastIntervalRestSeconds == 75)
        #expect(snapshot.intervalRestSetsLogged == 1)
        #expect(
            HuebneriteAskFitLog.thisExerciseLastIntervalRestDialog(snapshot: snapshot)
                == "Last interval rest this exercise was 1 minute, 15 seconds on Bike Intervals."
        )
    }

    @Test func idleAndExpiredRestDoNotInventAStart() {
        let bikeId = UUID()
        let live = session(
            name: "Intervals",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [bikeId],
            exercises: [
                (
                    "Bike Intervals",
                    bikeId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        intervalRest(durationSec: 90, timestamp: Date())
                    ]
                )
            ]
        )
        let now = Date()
        let idle = HuebneriteAskFitLog.querySnapshot(inProgress: live, restEndsAt: nil, now: now)
        #expect(idle.canUseLastIntervalRest == false)
        #expect(
            HuebneriteAskFitLog.useThisExerciseLastIntervalRestDialog(snapshot: idle, now: now)
                == HuebneriteAskFitLog.noRestTimerDialog
        )
        #expect(
            HuebneriteAskFitLog.thisExerciseLastIntervalRestDialog(snapshot: idle)
                == "Last interval rest this exercise was 1 minute, 30 seconds on Bike Intervals."
        )
        #expect(
            HuebneriteAskFitLog.thisExerciseIntervalRestSetsLoggedDialog(snapshot: idle)
                == "1 interval rest set logged on Bike Intervals."
        )

        let expired = HuebneriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(-5),
            now: now
        )
        #expect(expired.canUseLastIntervalRest == false)
        #expect(
            HuebneriteAskFitLog.useThisExerciseLastIntervalRestDialog(snapshot: expired, now: now)
                == HuebneriteAskFitLog.noRestTimerDialog
        )
    }

    @Test func remainingOneSecondCanUseFocusedLastIntervalRestWithoutStartingRest() {
        let bikeId = UUID()
        let live = session(
            name: "Intervals",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [bikeId],
            exercises: [
                (
                    "Bike Intervals",
                    bikeId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        intervalRest(durationSec: 210, timestamp: Date())
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = HuebneriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(1),
            now: now
        )
        #expect(snapshot.canUseLastIntervalRest)
        #expect(HuebneriteAskFitLog.lastIntervalRestTargetSeconds(snapshot: snapshot) == 210)
        #expect(
            HuebneriteAskFitLog.useThisExerciseLastIntervalRestDialog(snapshot: snapshot, now: now)
                == "Rest now 3 minutes, 30 seconds."
        )
    }

    @Test func intervalRestAboveCapStopsAtTenMinutesAndDoesNotSkip() {
        let bikeId = UUID()
        let live = session(
            name: "Intervals",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [bikeId],
            exercises: [
                (
                    "Bike Intervals",
                    bikeId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        intervalRest(durationSec: 900, timestamp: Date())
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = HuebneriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastIntervalRestSeconds == 900)
        #expect(HuebneriteAskFitLog.lastIntervalRestTargetSeconds(snapshot: snapshot) == 600)
        #expect(
            HuebneriteAskFitLog.useThisExerciseLastIntervalRestDialog(snapshot: snapshot, now: now)
                == "Rest now 10 minutes."
        )
        #expect(snapshot.canUseLastIntervalRest)
    }

    @Test func zeroDurationIntervalRestSkipsThatSetForRestButStillCountsTheSet() {
        let bikeId = UUID()
        let live = session(
            name: "Intervals",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [bikeId],
            exercises: [
                (
                    "Bike Intervals",
                    bikeId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        intervalRest(durationSec: 60, timestamp: Date().addingTimeInterval(-20)),
                        intervalRest(durationSec: 0, timestamp: Date())
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = HuebneriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastIntervalRestSeconds == 60)
        #expect(snapshot.intervalRestSetsLogged == 2)
        #expect(HuebneriteAskFitLog.lastIntervalRestTargetSeconds(snapshot: snapshot) == 60)
        #expect(
            HuebneriteAskFitLog.useThisExerciseLastIntervalRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute."
        )
        #expect(
            HuebneriteAskFitLog.thisExerciseIntervalRestSetsLoggedDialog(snapshot: snapshot)
                == "2 interval rest sets logged on Bike Intervals."
        )
    }

    @Test func finishedAndMissingSessionsStayQuiet() {
        let bikeId = UUID()
        let finished = session(
            name: "Intervals",
            endedAt: Date(),
            duration: 600,
            activeExerciseIds: [bikeId],
            completedExerciseIds: [bikeId],
            exercises: [
                (
                    "Bike Intervals",
                    bikeId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        intervalRest(durationSec: 90, timestamp: Date())
                    ]
                )
            ]
        )
        let now = Date()
        let finishedSnap = HuebneriteAskFitLog.querySnapshot(
            inProgress: finished,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(finishedSnap.inProgressWorkoutName == nil)
        #expect(finishedSnap.canUseLastIntervalRest == false)
        #expect(
            HuebneriteAskFitLog.useThisExerciseLastIntervalRestDialog(snapshot: finishedSnap, now: now)
                == HuebneriteAskFitLog.noInProgressDialog
        )
        #expect(
            HuebneriteAskFitLog.thisExerciseLastIntervalRestDialog(snapshot: finishedSnap)
                == HuebneriteAskFitLog.noInProgressDialog
        )

        let missing = HuebneriteAskFitLog.querySnapshot(
            inProgress: nil,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(missing.inProgressWorkoutName == nil)
        #expect(
            HuebneriteAskFitLog.thisExerciseIntervalRestSetsLoggedDialog(snapshot: missing)
                == HuebneriteAskFitLog.noInProgressDialog
        )
    }

    @Test func noExerciseInFocusStaysQuiet() {
        let bikeId = UUID()
        let live = session(
            name: "Intervals",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [],
            exercises: [
                (
                    "Bike Intervals",
                    bikeId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        intervalRest(durationSec: 90, timestamp: Date())
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = HuebneriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Intervals")
        #expect(snapshot.focusedExerciseName == nil)
        #expect(snapshot.lastIntervalRestSeconds == nil)
        #expect(snapshot.canUseLastIntervalRest == false)
        #expect(
            HuebneriteAskFitLog.thisExerciseLastIntervalRestDialog(snapshot: snapshot)
                == HuebneriteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            HuebneriteAskFitLog.useThisExerciseLastIntervalRestDialog(snapshot: snapshot, now: now)
                == HuebneriteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            HuebneriteAskFitLog.thisExerciseIntervalRestSetsLoggedDialog(snapshot: snapshot)
                == HuebneriteAskFitLog.noExerciseInFocusDialog
        )
    }

    @Test func openSlotElsewhereDoesNotMaskFocusedIntervalRest() {
        let bikeId = UUID()
        let bike = workoutExercise(
            "Bike Intervals",
            bikeId,
            1,
            "—",
            90,
            CardioPrescription(kind: .intervals)
        )
        let openSlot = WorkoutExercise(
            id: UUID(),
            resolution: .flexible(
                SlotBlueprint(
                    id: UUID(),
                    label: "Pick later",
                    targetedMuscles: [.other],
                    defaultExerciseId: nil
                )
            ),
            recommendedSets: 1,
            recommendedReps: "—"
        )
        let live = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Intervals", exercises: [bike, openSlot]),
            startTime: Date().addingTimeInterval(-200),
            exerciseLogs: [
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: bike,
                    loggedSets: [
                        intervalRest(durationSec: 75, timestamp: Date())
                    ]
                ),
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: openSlot,
                    loggedSets: []
                )
            ],
            activeExerciseIds: [bikeId]
        )
        let now = Date()
        let snapshot = HuebneriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.focusedExerciseName == "Bike Intervals")
        #expect(snapshot.lastIntervalRestSeconds == 75)
        #expect(snapshot.canUseLastIntervalRest)
        #expect(
            HuebneriteAskFitLog.thisExerciseLastIntervalRestDialog(snapshot: snapshot)
                == "Last interval rest this exercise was 1 minute, 15 seconds on Bike Intervals."
        )
        #expect(
            HuebneriteAskFitLog.useThisExerciseLastIntervalRestDialog(snapshot: snapshot, now: now)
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
                    targetedMuscles: [.other],
                    defaultExerciseId: nil
                )
            ),
            recommendedSets: 1,
            recommendedReps: "—"
        )
        let live = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Intervals", exercises: [openSlot]),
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
        let snapshot = HuebneriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Intervals")
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.focusedIsPlaceholder == false)
        #expect(snapshot.lastIntervalRestSeconds == nil)
        #expect(snapshot.canUseLastIntervalRest == false)
        #expect(
            HuebneriteAskFitLog.thisExerciseLastIntervalRestDialog(snapshot: snapshot)
                == HuebneriteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            HuebneriteAskFitLog.useThisExerciseLastIntervalRestDialog(snapshot: snapshot, now: now)
                == HuebneriteAskFitLog.noExerciseInFocusDialog
        )
    }

    @Test func intervalRestStillAppliesWhenLaterRowsAreIncomplete() {
        let bikeId = UUID()
        let runId = UUID()
        let live = session(
            name: "Intervals",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [bikeId],
            completedExerciseIds: [],
            exercises: [
                (
                    "Bike Intervals",
                    bikeId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        intervalRest(durationSec: 45, timestamp: Date().addingTimeInterval(-20)),
                        intervalWork(durationSec: 75, timestamp: Date())
                    ]
                ),
                (
                    "Track Repeats",
                    runId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    []
                )
            ]
        )
        let now = Date()
        let snapshot = HuebneriteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.isReadyToFinish == false)
        #expect(snapshot.canUseLastIntervalRest)
        #expect(snapshot.intervalRestSetsLogged == 1)
        #expect(
            HuebneriteAskFitLog.thisExerciseIntervalRestSetsLoggedDialog(snapshot: snapshot)
                == "1 interval rest set logged on Bike Intervals."
        )
        #expect(
            HuebneriteAskFitLog.useThisExerciseLastIntervalRestDialog(snapshot: snapshot, now: now)
                == "Rest now 45 seconds."
        )
    }

    @Test func huebneriteSessionSnapshotRoundTripsThroughIntentBridge() {
        let original = FitLogIntentBridge.HuebneriteSessionSnapshot(
            inProgressWorkoutName: "Intervals",
            focusedExerciseName: "Bike Intervals",
            focusedIsIncomplete: true,
            focusedIsPlaceholder: false,
            lastIntervalRestSeconds: 40,
            lastIntervalRestExerciseName: "Bike Intervals",
            intervalRestSetsLogged: 2,
            canUseLastIntervalRest: true,
            restEndsAtEpoch: 1_700_000_090,
            hasOpenPlaceholder: false,
            isReadyToFinish: false
        )
        FitLogIntentBridge.publishHuebneriteSessionSnapshot(original)
        let loaded = FitLogIntentBridge.loadHuebneriteSessionSnapshot()
        #expect(loaded == original)

        let restEnds = Date(timeIntervalSince1970: Date().timeIntervalSince1970 + 45)
        FitLogIntentBridge.publishHuebneriteRestEndsAt(restEnds)
        let loadedRest = FitLogIntentBridge.loadHuebneriteRestEndsAt()
        #expect(loadedRest != nil)
        #expect(HuebneriteAskFitLog.remainingRestSeconds(restEndsAt: loadedRest) != nil)

        FitLogIntentBridge.publishHuebneriteRestEndsAt(Date().addingTimeInterval(-5))
        #expect(FitLogIntentBridge.loadHuebneriteRestEndsAt() == nil)

        FitLogIntentBridge.queueUseThisExerciseLastIntervalRestTime()
        #expect(FitLogIntentBridge.consumePendingUseThisExerciseLastIntervalRestTime())
        #expect(FitLogIntentBridge.consumePendingUseThisExerciseLastIntervalRestTime() == false)
    }

    // MARK: - Fixtures

    private func intervalRest(durationSec: Int, timestamp: Date) -> LoggedSet {
        LoggedSet(
            id: UUID(),
            weight: 0,
            reps: 0,
            restTime: 0,
            timestamp: timestamp,
            setType: .intervalRest,
            cardioMetrics: CardioMetrics(durationSec: durationSec, source: .timer)
        )
    }

    private func intervalWork(durationSec: Int, timestamp: Date) -> LoggedSet {
        LoggedSet(
            id: UUID(),
            weight: 0,
            reps: 0,
            restTime: 0,
            timestamp: timestamp,
            setType: .intervalWork,
            cardioMetrics: CardioMetrics(durationSec: durationSec, source: .timer)
        )
    }

    private func timedHold(restTime: Int, timestamp: Date) -> LoggedSet {
        LoggedSet(
            id: UUID(),
            weight: 0,
            reps: 30,
            restTime: restTime,
            timestamp: timestamp,
            setType: .timed
        )
    }

    private func working(restTime: Int, timestamp: Date) -> LoggedSet {
        LoggedSet(
            id: UUID(),
            weight: 135,
            reps: 10,
            restTime: restTime,
            timestamp: timestamp,
            setType: .working
        )
    }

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

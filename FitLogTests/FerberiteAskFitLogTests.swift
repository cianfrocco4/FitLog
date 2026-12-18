//
//  FerberiteAskFitLogTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct FerberiteAskFitLogTests {

    @Test func previousLastIntervalRestIgnoresFocusedAndSkipsWorkSteadyTimedAndWorking() {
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
                        intervalWork(durationSec: 120, timestamp: Date().addingTimeInterval(-90)),
                        intervalRest(durationSec: 50, timestamp: Date().addingTimeInterval(-60)),
                        timedHold(restTime: 75, timestamp: Date().addingTimeInterval(-40)),
                        working(restTime: 180, timestamp: Date().addingTimeInterval(-20))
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
        let snapshot = FerberiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Intervals")
        #expect(snapshot.focusedExerciseName == "Bike Intervals")
        #expect(snapshot.previousExerciseName == "Track Repeats")
        #expect(snapshot.lastIntervalRestSeconds == 50)
        #expect(snapshot.lastIntervalRestExerciseName == "Track Repeats")
        #expect(snapshot.intervalRestSetsLogged == 1)
        #expect(snapshot.canUseLastIntervalRest)
        #expect(FerberiteAskFitLog.lastIntervalRestTargetSeconds(snapshot: snapshot) == 50)
        #expect(
            FerberiteAskFitLog.usePreviousExerciseLastIntervalRestDialog(snapshot: snapshot, now: now)
                == "Rest now 50 seconds."
        )
        #expect(
            FerberiteAskFitLog.previousExerciseLastIntervalRestDialog(snapshot: snapshot)
                == "Last interval rest previous exercise was 50 seconds on Track Repeats."
        )
        #expect(
            FerberiteAskFitLog.previousExerciseIntervalRestSetsLoggedDialog(snapshot: snapshot)
                == "1 interval rest set logged on Track Repeats."
        )
    }

    @Test func previousIntervalWorkOnlyDoesNotBorrowLastIntervalRestFromFocusedOrTwoBack() {
        let flyId = UUID()
        let runId = UUID()
        let bikeId = UUID()
        let live = session(
            name: "Intervals",
            endedAt: nil,
            duration: 600,
            activeExerciseIds: [bikeId],
            completedExerciseIds: [flyId, runId],
            exercises: [
                (
                    "Row Repeats",
                    flyId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        intervalRest(durationSec: 180, timestamp: Date().addingTimeInterval(-80))
                    ]
                ),
                (
                    "Track Repeats",
                    runId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        intervalWork(durationSec: 40, timestamp: Date().addingTimeInterval(-20))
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
        let snapshot = FerberiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.previousExerciseName == "Track Repeats")
        #expect(snapshot.lastIntervalRestSeconds == nil)
        #expect(snapshot.intervalRestSetsLogged == 0)
        #expect(snapshot.canUseLastIntervalRest == false)
        #expect(
            FerberiteAskFitLog.previousExerciseLastIntervalRestDialog(snapshot: snapshot)
                == FerberiteAskFitLog.noIntervalRestDialog
        )
        #expect(
            FerberiteAskFitLog.previousExerciseIntervalRestSetsLoggedDialog(snapshot: snapshot)
                == FerberiteAskFitLog.noIntervalRestSetsDialog
        )
        #expect(
            FerberiteAskFitLog.usePreviousExerciseLastIntervalRestDialog(snapshot: snapshot, now: now)
                == FerberiteAskFitLog.noIntervalRestDialog
        )
    }

    @Test func laterIntervalRestOnPreviousRowBeatsEarlierOnSameRow() {
        let runId = UUID()
        let bikeId = UUID()
        let live = session(
            name: "Intervals",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [bikeId],
            exercises: [
                (
                    "Track Repeats",
                    runId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        intervalRest(durationSec: 40, timestamp: Date().addingTimeInterval(-30)),
                        intervalRest(durationSec: 70, timestamp: Date().addingTimeInterval(-10))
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
        let snapshot = FerberiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastIntervalRestSeconds == 70)
        #expect(snapshot.lastIntervalRestExerciseName == "Track Repeats")
        #expect(snapshot.intervalRestSetsLogged == 2)
        #expect(
            FerberiteAskFitLog.previousExerciseLastIntervalRestDialog(snapshot: snapshot)
                == "Last interval rest previous exercise was 1 minute, 10 seconds on Track Repeats."
        )
        #expect(
            FerberiteAskFitLog.previousExerciseIntervalRestSetsLoggedDialog(snapshot: snapshot)
                == "2 interval rest sets logged on Track Repeats."
        )
    }

    @Test func timedWorkingDropSetFailureAmrapAndSteadyStateDoNotCountAsIntervalRest() {
        let runId = UUID()
        let bikeId = UUID()
        let live = session(
            name: "Intervals",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [bikeId],
            exercises: [
                (
                    "Track Repeats",
                    runId,
                    3,
                    "8",
                    90,
                    nil,
                    [
                        timedHold(restTime: 90, timestamp: Date().addingTimeInterval(-50)),
                        working(restTime: 120, timestamp: Date().addingTimeInterval(-40)),
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 80,
                            timestamp: Date().addingTimeInterval(-30),
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 70,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .failure
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 12,
                            restTime: 60,
                            timestamp: Date().addingTimeInterval(-10),
                            setType: .amrap
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 0,
                            reps: 0,
                            restTime: 50,
                            timestamp: Date().addingTimeInterval(-5),
                            setType: .steadyState,
                            cardioMetrics: CardioMetrics(durationSec: 300, source: .timer)
                        )
                    ]
                ),
                (
                    "Bike Intervals",
                    bikeId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    []
                )
            ]
        )
        let now = Date()
        let snapshot = FerberiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastIntervalRestSeconds == nil)
        #expect(snapshot.intervalRestSetsLogged == 0)
        #expect(snapshot.canUseLastIntervalRest == false)
        #expect(
            FerberiteAskFitLog.previousExerciseLastIntervalRestDialog(snapshot: snapshot)
                == FerberiteAskFitLog.noIntervalRestDialog
        )
    }

    @Test func durationPrefersCardioMetricsOverRestTime() {
        let runId = UUID()
        let bikeId = UUID()
        let live = session(
            name: "Intervals",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [bikeId],
            exercises: [
                (
                    "Track Repeats",
                    runId,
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
                ),
                (
                    "Bike Intervals",
                    bikeId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    []
                )
            ]
        )
        let now = Date()
        let snapshot = FerberiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastIntervalRestSeconds == 45)
        #expect(FerberiteAskFitLog.lastIntervalRestTargetSeconds(snapshot: snapshot) == 45)
        #expect(
            FerberiteAskFitLog.usePreviousExerciseLastIntervalRestDialog(snapshot: snapshot, now: now)
                == "Rest now 45 seconds."
        )
    }

    @Test func restTimeFallbackWhenIntervalRestHasNoDurationMetrics() {
        let runId = UUID()
        let bikeId = UUID()
        let live = session(
            name: "Intervals",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [bikeId],
            exercises: [
                (
                    "Track Repeats",
                    runId,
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
                ),
                (
                    "Bike Intervals",
                    bikeId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    []
                )
            ]
        )
        let now = Date()
        let snapshot = FerberiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastIntervalRestSeconds == 75)
        #expect(snapshot.intervalRestSetsLogged == 1)
        #expect(
            FerberiteAskFitLog.previousExerciseLastIntervalRestDialog(snapshot: snapshot)
                == "Last interval rest previous exercise was 1 minute, 15 seconds on Track Repeats."
        )
    }

    @Test func idleAndExpiredRestDoNotInventAStart() {
        let runId = UUID()
        let bikeId = UUID()
        let live = session(
            name: "Intervals",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [bikeId],
            exercises: [
                (
                    "Track Repeats",
                    runId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        intervalRest(durationSec: 90, timestamp: Date())
                    ]
                ),
                (
                    "Bike Intervals",
                    bikeId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    []
                )
            ]
        )
        let now = Date()
        let idle = FerberiteAskFitLog.querySnapshot(inProgress: live, restEndsAt: nil, now: now)
        #expect(idle.canUseLastIntervalRest == false)
        #expect(
            FerberiteAskFitLog.usePreviousExerciseLastIntervalRestDialog(snapshot: idle, now: now)
                == FerberiteAskFitLog.noRestTimerDialog
        )
        #expect(
            FerberiteAskFitLog.previousExerciseLastIntervalRestDialog(snapshot: idle)
                == "Last interval rest previous exercise was 1 minute, 30 seconds on Track Repeats."
        )
        #expect(
            FerberiteAskFitLog.previousExerciseIntervalRestSetsLoggedDialog(snapshot: idle)
                == "1 interval rest set logged on Track Repeats."
        )

        let expired = FerberiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(-5),
            now: now
        )
        #expect(expired.canUseLastIntervalRest == false)
        #expect(
            FerberiteAskFitLog.usePreviousExerciseLastIntervalRestDialog(snapshot: expired, now: now)
                == FerberiteAskFitLog.noRestTimerDialog
        )
    }

    @Test func remainingOneSecondCanUsePreviousLastIntervalRestWithoutStartingRest() {
        let runId = UUID()
        let bikeId = UUID()
        let live = session(
            name: "Intervals",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [bikeId],
            exercises: [
                (
                    "Track Repeats",
                    runId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        intervalRest(durationSec: 210, timestamp: Date())
                    ]
                ),
                (
                    "Bike Intervals",
                    bikeId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    []
                )
            ]
        )
        let now = Date()
        let snapshot = FerberiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(1),
            now: now
        )
        #expect(snapshot.canUseLastIntervalRest)
        #expect(FerberiteAskFitLog.lastIntervalRestTargetSeconds(snapshot: snapshot) == 210)
        #expect(
            FerberiteAskFitLog.usePreviousExerciseLastIntervalRestDialog(snapshot: snapshot, now: now)
                == "Rest now 3 minutes, 30 seconds."
        )
    }

    @Test func intervalRestAboveCapStopsAtTenMinutesAndDoesNotSkip() {
        let runId = UUID()
        let bikeId = UUID()
        let live = session(
            name: "Intervals",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [bikeId],
            exercises: [
                (
                    "Track Repeats",
                    runId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        intervalRest(durationSec: 900, timestamp: Date())
                    ]
                ),
                (
                    "Bike Intervals",
                    bikeId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    []
                )
            ]
        )
        let now = Date()
        let snapshot = FerberiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastIntervalRestSeconds == 900)
        #expect(FerberiteAskFitLog.lastIntervalRestTargetSeconds(snapshot: snapshot) == 600)
        #expect(
            FerberiteAskFitLog.usePreviousExerciseLastIntervalRestDialog(snapshot: snapshot, now: now)
                == "Rest now 10 minutes."
        )
        #expect(snapshot.canUseLastIntervalRest)
    }

    @Test func zeroDurationIntervalRestSkipsThatSetForRestButStillCountsTheSet() {
        let runId = UUID()
        let bikeId = UUID()
        let live = session(
            name: "Intervals",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [bikeId],
            exercises: [
                (
                    "Track Repeats",
                    runId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        intervalRest(durationSec: 60, timestamp: Date().addingTimeInterval(-20)),
                        intervalRest(durationSec: 0, timestamp: Date())
                    ]
                ),
                (
                    "Bike Intervals",
                    bikeId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    []
                )
            ]
        )
        let now = Date()
        let snapshot = FerberiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastIntervalRestSeconds == 60)
        #expect(snapshot.intervalRestSetsLogged == 2)
        #expect(FerberiteAskFitLog.lastIntervalRestTargetSeconds(snapshot: snapshot) == 60)
        #expect(
            FerberiteAskFitLog.usePreviousExerciseLastIntervalRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute."
        )
        #expect(
            FerberiteAskFitLog.previousExerciseIntervalRestSetsLoggedDialog(snapshot: snapshot)
                == "2 interval rest sets logged on Track Repeats."
        )
    }

    @Test func finishedAndMissingSessionsStayQuiet() {
        let runId = UUID()
        let bikeId = UUID()
        let finished = session(
            name: "Intervals",
            endedAt: Date(),
            duration: 600,
            activeExerciseIds: [bikeId],
            completedExerciseIds: [runId, bikeId],
            exercises: [
                (
                    "Track Repeats",
                    runId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        intervalRest(durationSec: 90, timestamp: Date())
                    ]
                ),
                (
                    "Bike Intervals",
                    bikeId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    []
                )
            ]
        )
        let now = Date()
        let finishedSnap = FerberiteAskFitLog.querySnapshot(
            inProgress: finished,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(finishedSnap.inProgressWorkoutName == nil)
        #expect(finishedSnap.canUseLastIntervalRest == false)
        #expect(
            FerberiteAskFitLog.usePreviousExerciseLastIntervalRestDialog(snapshot: finishedSnap, now: now)
                == FerberiteAskFitLog.noInProgressDialog
        )
        #expect(
            FerberiteAskFitLog.previousExerciseLastIntervalRestDialog(snapshot: finishedSnap)
                == FerberiteAskFitLog.noInProgressDialog
        )
        #expect(
            FerberiteAskFitLog.previousExerciseIntervalRestSetsLoggedDialog(snapshot: finishedSnap)
                == FerberiteAskFitLog.noInProgressDialog
        )

        let missing = FerberiteAskFitLog.querySnapshot(inProgress: nil, restEndsAt: nil)
        #expect(
            FerberiteAskFitLog.previousExerciseIntervalRestSetsLoggedDialog(snapshot: missing)
                == FerberiteAskFitLog.noInProgressDialog
        )
    }

    @Test func noExerciseInFocusStaysQuietEvenWhenEarlierRowsHaveIntervalRest() {
        let runId = UUID()
        let bikeId = UUID()
        let live = session(
            name: "Intervals",
            endedAt: nil,
            duration: 200,
            activeExerciseIds: [],
            exercises: [
                (
                    "Track Repeats",
                    runId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    [
                        intervalRest(durationSec: 90, timestamp: Date())
                    ]
                ),
                (
                    "Bike Intervals",
                    bikeId,
                    1,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    []
                )
            ]
        )
        let now = Date()
        let snapshot = FerberiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == nil)
        #expect(snapshot.previousExerciseName == nil)
        #expect(snapshot.canUseLastIntervalRest == false)
        #expect(
            FerberiteAskFitLog.usePreviousExerciseLastIntervalRestDialog(snapshot: snapshot, now: now)
                == FerberiteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            FerberiteAskFitLog.previousExerciseLastIntervalRestDialog(snapshot: snapshot)
                == FerberiteAskFitLog.noExerciseInFocusDialog
        )
        #expect(
            FerberiteAskFitLog.previousExerciseIntervalRestSetsLoggedDialog(snapshot: snapshot)
                == FerberiteAskFitLog.noExerciseInFocusDialog
        )
    }

    @Test func firstFocusedExerciseHasNoPrevious() {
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
        let snapshot = FerberiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == "Bike Intervals")
        #expect(snapshot.previousExerciseName == nil)
        #expect(snapshot.canUseLastIntervalRest == false)
        #expect(
            FerberiteAskFitLog.usePreviousExerciseLastIntervalRestDialog(snapshot: snapshot, now: now)
                == FerberiteAskFitLog.noPreviousExerciseDialog
        )
        #expect(
            FerberiteAskFitLog.previousExerciseLastIntervalRestDialog(snapshot: snapshot)
                == FerberiteAskFitLog.noPreviousExerciseDialog
        )
        #expect(
            FerberiteAskFitLog.previousExerciseIntervalRestSetsLoggedDialog(snapshot: snapshot)
                == FerberiteAskFitLog.noPreviousExerciseDialog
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
        let fly = workoutExercise(
            "Row Repeats",
            flyId,
            1,
            "—",
            90,
            CardioPrescription(kind: .intervals)
        )
        let incline = workoutExercise(
            "Bike Intervals",
            inclineId,
            1,
            "—",
            90,
            CardioPrescription(kind: .intervals)
        )
        let live = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Intervals", exercises: [fly, openSlot, incline]),
            startTime: Date().addingTimeInterval(-200),
            exerciseLogs: [
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: fly,
                    loggedSets: [
                        intervalRest(durationSec: 90, timestamp: Date().addingTimeInterval(-40))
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
        let snapshot = FerberiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.focusedExerciseName == "Bike Intervals")
        #expect(snapshot.previousIsPlaceholder)
        #expect(snapshot.lastIntervalRestSeconds == nil)
        #expect(snapshot.canUseLastIntervalRest == false)
        #expect(
            FerberiteAskFitLog.previousExerciseLastIntervalRestDialog(snapshot: snapshot)
                == "Intervals still has an open slot."
        )
        #expect(
            FerberiteAskFitLog.usePreviousExerciseLastIntervalRestDialog(snapshot: snapshot, now: now)
                == "Intervals still has an open slot."
        )
    }

    @Test func previousIntervalRestStillAppliesWhenFocusedIsIncomplete() {
        let runId = UUID()
        let bikeId = UUID()
        let live = session(
            name: "Intervals",
            endedAt: nil,
            duration: 200,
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
                        intervalRest(durationSec: 45, timestamp: Date().addingTimeInterval(-20))
                    ]
                ),
                (
                    "Bike Intervals",
                    bikeId,
                    3,
                    "—",
                    90,
                    CardioPrescription(kind: .intervals),
                    []
                )
            ]
        )
        let now = Date()
        let snapshot = FerberiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedIsIncomplete)
        #expect(snapshot.canUseLastIntervalRest)
        #expect(snapshot.intervalRestSetsLogged == 1)
        #expect(
            FerberiteAskFitLog.previousExerciseIntervalRestSetsLoggedDialog(snapshot: snapshot)
                == "1 interval rest set logged on Track Repeats."
        )
        #expect(
            FerberiteAskFitLog.usePreviousExerciseLastIntervalRestDialog(snapshot: snapshot, now: now)
                == "Rest now 45 seconds."
        )
    }

    @Test func ferberiteSessionSnapshotRoundTripsThroughIntentBridge() {
        let original = FitLogIntentBridge.FerberiteSessionSnapshot(
            inProgressWorkoutName: "Intervals",
            focusedExerciseName: "Bike Intervals",
            focusedIsIncomplete: true,
            focusedIsPlaceholder: false,
            previousExerciseName: "Track Repeats",
            previousIsIncomplete: false,
            previousIsPlaceholder: false,
            lastIntervalRestSeconds: 40,
            lastIntervalRestExerciseName: "Track Repeats",
            intervalRestSetsLogged: 2,
            canUseLastIntervalRest: true,
            restEndsAtEpoch: 1_700_000_090,
            hasOpenPlaceholder: false,
            isReadyToFinish: false
        )
        FitLogIntentBridge.publishFerberiteSessionSnapshot(original)
        let loaded = FitLogIntentBridge.loadFerberiteSessionSnapshot()
        #expect(loaded == original)

        let restEnds = Date(timeIntervalSince1970: Date().timeIntervalSince1970 + 45)
        FitLogIntentBridge.publishFerberiteRestEndsAt(restEnds)
        let loadedRest = FitLogIntentBridge.loadFerberiteRestEndsAt()
        #expect(loadedRest != nil)
        #expect(FerberiteAskFitLog.remainingRestSeconds(restEndsAt: loadedRest) != nil)

        FitLogIntentBridge.publishFerberiteRestEndsAt(Date().addingTimeInterval(-5))
        #expect(FitLogIntentBridge.loadFerberiteRestEndsAt() == nil)

        FitLogIntentBridge.queueUsePreviousExerciseLastIntervalRestTime()
        #expect(FitLogIntentBridge.consumePendingUsePreviousExerciseLastIntervalRestTime())
        #expect(FitLogIntentBridge.consumePendingUsePreviousExerciseLastIntervalRestTime() == false)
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

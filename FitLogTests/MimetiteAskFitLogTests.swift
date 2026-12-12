//
//  MimetiteAskFitLogTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct MimetiteAskFitLogTests {

    @Test func lastAmrapRestIgnoresWarmupWorkingDropSetFailureAndSkipsCardio() {
        let benchId = UUID()
        let inclineId = UUID()
        let zone2Id = UUID()
        let live = session(
            name: "Push A",
            endedAt: nil,
            duration: 600,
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
                            restTime: 40,
                            timestamp: Date().addingTimeInterval(-90),
                            setType: .warmup
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 8,
                            restTime: 150,
                            timestamp: Date().addingTimeInterval(-30),
                            setType: .working
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 165,
                            reps: 8,
                            restTime: 110,
                            timestamp: Date().addingTimeInterval(-25),
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 135, reps: 6)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 6,
                            restTime: 80,
                            timestamp: Date().addingTimeInterval(-22),
                            setType: .failure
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
                            reps: 15,
                            restTime: 75,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .amrap
                        )
                    ]
                ),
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
                            cardioMetrics: CardioMetrics(durationSec: 45 * 60)
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = MimetiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Push A")
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.lastAmrapRestSeconds == 75)
        #expect(snapshot.lastAmrapRestExerciseName == "Incline Press")
        #expect(snapshot.amrapSetsLogged == 1)
        #expect(snapshot.canUseLastAmrapRest)
        #expect(MimetiteAskFitLog.lastAmrapRestTargetSeconds(snapshot: snapshot) == 75)
        #expect(
            MimetiteAskFitLog.useThisWorkoutLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute, 15 seconds."
        )
        #expect(
            MimetiteAskFitLog.thisWorkoutLastAmrapRestDialog(snapshot: snapshot)
                == "Last AMRAP rest this workout was 1 minute, 15 seconds on Incline Press."
        )
        #expect(
            MimetiteAskFitLog.thisWorkoutAmrapSetsLoggedDialog(snapshot: snapshot)
                == "1 AMRAP set logged this workout."
        )
    }

    @Test func workingOnlyDoesNotBorrowWorkingRestAsAmrap() {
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
                            restTime: 120,
                            timestamp: Date(),
                            setType: .working
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = MimetiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastAmrapRestSeconds == nil)
        #expect(snapshot.amrapSetsLogged == 0)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            MimetiteAskFitLog.useThisWorkoutLastAmrapRestDialog(snapshot: snapshot, now: now)
                == MimetiteAskFitLog.noAmrapRestDialog
        )
        #expect(
            MimetiteAskFitLog.thisWorkoutLastAmrapRestDialog(snapshot: snapshot)
                == MimetiteAskFitLog.noAmrapRestDialog
        )
        #expect(
            MimetiteAskFitLog.thisWorkoutAmrapSetsLoggedDialog(snapshot: snapshot)
                == MimetiteAskFitLog.noAmrapSetsDialog
        )
    }

    @Test func warmupOnlyDoesNotBorrowWarmupRestAsAmrap() {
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
                            restTime: 90,
                            timestamp: Date(),
                            setType: .warmup
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = MimetiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastAmrapRestSeconds == nil)
        #expect(snapshot.amrapSetsLogged == 0)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            MimetiteAskFitLog.thisWorkoutLastAmrapRestDialog(snapshot: snapshot)
                == MimetiteAskFitLog.noAmrapRestDialog
        )
    }

    @Test func dropSetAndDropSegmentsDoNotCountAsAmrap() {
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
                            reps: 6,
                            restTime: 80,
                            timestamp: Date(),
                            setType: .working,
                            dropSegments: [DropSetSegment(weight: 155, reps: 8)]
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 155,
                            reps: 8,
                            restTime: 70,
                            timestamp: Date().addingTimeInterval(-5),
                            setType: .dropSet
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = MimetiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastAmrapRestSeconds == nil)
        #expect(snapshot.amrapSetsLogged == 0)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            MimetiteAskFitLog.thisWorkoutLastAmrapRestDialog(snapshot: snapshot)
                == MimetiteAskFitLog.noAmrapRestDialog
        )
    }

    @Test func failureTimedAndIntervalRestDoNotCountAsAmrap() {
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
                            reps: 6,
                            restTime: 95,
                            timestamp: Date().addingTimeInterval(-30),
                            setType: .failure
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 95,
                            reps: 0,
                            restTime: 85,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .timed
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 0,
                            reps: 0,
                            restTime: 45,
                            timestamp: Date(),
                            setType: .intervalRest
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = MimetiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastAmrapRestSeconds == nil)
        #expect(snapshot.amrapSetsLogged == 0)
        #expect(snapshot.canUseLastAmrapRest == false)
    }

    @Test func laterAmrapRestBeatsEarlierOnAnyRow() {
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
                            reps: 15,
                            restTime: 40,
                            timestamp: Date().addingTimeInterval(-30),
                            setType: .amrap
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
                            reps: 18,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .amrap
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = MimetiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastAmrapRestSeconds == 90)
        #expect(snapshot.lastAmrapRestExerciseName == "Incline Press")
        #expect(snapshot.amrapSetsLogged == 2)
        #expect(
            MimetiteAskFitLog.thisWorkoutLastAmrapRestDialog(snapshot: snapshot)
                == "Last AMRAP rest this workout was 1 minute, 30 seconds on Incline Press."
        )
        #expect(
            MimetiteAskFitLog.useThisWorkoutLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute, 30 seconds."
        )
        #expect(
            MimetiteAskFitLog.thisWorkoutAmrapSetsLoggedDialog(snapshot: snapshot)
                == "2 AMRAP sets logged this workout."
        )
    }

    @Test func idleAndExpiredRestDoNotInventAStart() {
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
                            reps: 15,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .amrap
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let idle = MimetiteAskFitLog.querySnapshot(inProgress: live, restEndsAt: nil, now: now)
        #expect(idle.canUseLastAmrapRest == false)
        #expect(
            MimetiteAskFitLog.useThisWorkoutLastAmrapRestDialog(snapshot: idle, now: now)
                == MimetiteAskFitLog.noRestTimerDialog
        )
        #expect(
            MimetiteAskFitLog.thisWorkoutLastAmrapRestDialog(snapshot: idle)
                == "Last AMRAP rest this workout was 1 minute, 30 seconds on Bench Press."
        )
        #expect(
            MimetiteAskFitLog.thisWorkoutAmrapSetsLoggedDialog(snapshot: idle)
                == "1 AMRAP set logged this workout."
        )

        let expired = MimetiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(-5),
            now: now
        )
        #expect(expired.canUseLastAmrapRest == false)
        #expect(
            MimetiteAskFitLog.useThisWorkoutLastAmrapRestDialog(snapshot: expired, now: now)
                == MimetiteAskFitLog.noRestTimerDialog
        )
    }

    @Test func remainingOneSecondCanUseLastAmrapRestWithoutStartingRest() {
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
                            reps: 15,
                            restTime: 210,
                            timestamp: Date(),
                            setType: .amrap
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = MimetiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(1),
            now: now
        )
        #expect(snapshot.canUseLastAmrapRest)
        #expect(MimetiteAskFitLog.lastAmrapRestTargetSeconds(snapshot: snapshot) == 210)
        #expect(
            MimetiteAskFitLog.useThisWorkoutLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Rest now 3 minutes, 30 seconds."
        )
    }

    @Test func amrapRestAboveCapStopsAtTenMinutesAndDoesNotSkip() {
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
                            reps: 20,
                            restTime: 900,
                            timestamp: Date(),
                            setType: .amrap
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = MimetiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastAmrapRestSeconds == 900)
        #expect(MimetiteAskFitLog.lastAmrapRestTargetSeconds(snapshot: snapshot) == 600)
        #expect(
            MimetiteAskFitLog.useThisWorkoutLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Rest now 10 minutes."
        )
        #expect(snapshot.canUseLastAmrapRest)
    }

    @Test func zeroAmrapRestSkipsThatSetForRestButStillCountsTheSet() {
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
                            reps: 15,
                            restTime: 60,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .amrap
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 155,
                            reps: 18,
                            restTime: 0,
                            timestamp: Date(),
                            setType: .amrap
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = MimetiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastAmrapRestSeconds == 60)
        #expect(snapshot.amrapSetsLogged == 2)
        #expect(MimetiteAskFitLog.lastAmrapRestTargetSeconds(snapshot: snapshot) == 60)
        #expect(
            MimetiteAskFitLog.useThisWorkoutLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute."
        )
        #expect(
            MimetiteAskFitLog.thisWorkoutAmrapSetsLoggedDialog(snapshot: snapshot)
                == "2 AMRAP sets logged this workout."
        )
    }

    @Test func finishedAndMissingSessionsStayQuiet() {
        let benchId = UUID()
        let finished = session(
            name: "Push A",
            endedAt: Date(),
            duration: 600,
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
                            reps: 15,
                            restTime: 75,
                            timestamp: Date(),
                            setType: .amrap
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let finishedSnapshot = MimetiteAskFitLog.querySnapshot(
            inProgress: finished,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(finishedSnapshot.inProgressWorkoutName == nil)
        #expect(finishedSnapshot.canUseLastAmrapRest == false)
        #expect(
            MimetiteAskFitLog.useThisWorkoutLastAmrapRestDialog(snapshot: finishedSnapshot, now: now)
                == MimetiteAskFitLog.noInProgressDialog
        )
        #expect(
            MimetiteAskFitLog.thisWorkoutLastAmrapRestDialog(snapshot: finishedSnapshot)
                == MimetiteAskFitLog.noInProgressDialog
        )
        #expect(
            MimetiteAskFitLog.thisWorkoutAmrapSetsLoggedDialog(snapshot: finishedSnapshot)
                == MimetiteAskFitLog.noInProgressDialog
        )

        let missing = MimetiteAskFitLog.querySnapshot(inProgress: nil, restEndsAt: nil)
        #expect(
            MimetiteAskFitLog.thisWorkoutAmrapSetsLoggedDialog(snapshot: missing)
                == MimetiteAskFitLog.noInProgressDialog
        )
    }

    @Test func openPlaceholderDoesNotInventAmrapRestFromTheSlot() {
        let benchId = UUID()
        let flyId = UUID()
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
        let bench = workoutExercise("Bench Press", benchId, 3, "8", 90, nil)
        let fly = workoutExercise("Chest Fly", flyId, 3, "12", 60, nil)
        let live = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push A", exercises: [bench, openSlot, fly]),
            startTime: Date().addingTimeInterval(-200),
            exerciseLogs: [
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: bench,
                    loggedSets: [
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
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: openSlot,
                    loggedSets: [
                        LoggedSet(
                            id: UUID(),
                            weight: 0,
                            reps: 15,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .amrap
                        )
                    ]
                ),
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: fly,
                    loggedSets: []
                )
            ],
            activeExerciseIds: [benchId]
        )
        let now = Date()
        let snapshot = MimetiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.lastAmrapRestSeconds == nil)
        #expect(snapshot.amrapSetsLogged == 0)
        #expect(snapshot.canUseLastAmrapRest == false)
        #expect(
            MimetiteAskFitLog.thisWorkoutLastAmrapRestDialog(snapshot: snapshot)
                == "Push A still has an open slot."
        )
        #expect(
            MimetiteAskFitLog.useThisWorkoutLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Push A still has an open slot."
        )
        #expect(
            MimetiteAskFitLog.thisWorkoutAmrapSetsLoggedDialog(snapshot: snapshot)
                == "Push A still has an open slot."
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
                            weight: 95,
                            reps: 8,
                            restTime: 45,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .warmup
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 185,
                            reps: 15,
                            restTime: 75,
                            timestamp: Date(),
                            setType: .amrap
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
        let snapshot = MimetiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.isReadyToFinish == false)
        #expect(snapshot.canUseLastAmrapRest)
        #expect(snapshot.amrapSetsLogged == 1)
        #expect(
            MimetiteAskFitLog.thisWorkoutAmrapSetsLoggedDialog(snapshot: snapshot)
                == "1 AMRAP set logged this workout."
        )
        #expect(
            MimetiteAskFitLog.useThisWorkoutLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute, 15 seconds."
        )
    }

    @Test func noFocusDoesNotBlockThisWorkoutAmrapRest() {
        let benchId = UUID()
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
                            reps: 15,
                            restTime: 50,
                            timestamp: Date(),
                            setType: .amrap
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = MimetiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == nil)
        #expect(snapshot.canUseLastAmrapRest)
        #expect(snapshot.lastAmrapRestSeconds == 50)
        #expect(
            MimetiteAskFitLog.useThisWorkoutLastAmrapRestDialog(snapshot: snapshot, now: now)
                == "Rest now 50 seconds."
        )
    }

    @Test func mimetiteSessionSnapshotRoundTripsThroughIntentBridge() {
        let original = FitLogIntentBridge.MimetiteSessionSnapshot(
            inProgressWorkoutName: "Push A",
            focusedExerciseName: "Bench Press",
            focusedIsIncomplete: true,
            lastAmrapRestSeconds: 40,
            lastAmrapRestExerciseName: "Bench Press",
            amrapSetsLogged: 2,
            canUseLastAmrapRest: true,
            restEndsAtEpoch: 1_700_000_090,
            hasOpenPlaceholder: false,
            isReadyToFinish: false
        )
        FitLogIntentBridge.publishMimetiteSessionSnapshot(original)
        let loaded = FitLogIntentBridge.loadMimetiteSessionSnapshot()
        #expect(loaded == original)

        let restEnds = Date(timeIntervalSince1970: Date().timeIntervalSince1970 + 45)
        FitLogIntentBridge.publishMimetiteRestEndsAt(restEnds)
        let loadedRest = FitLogIntentBridge.loadMimetiteRestEndsAt()
        #expect(loadedRest != nil)
        #expect(MimetiteAskFitLog.remainingRestSeconds(restEndsAt: loadedRest) != nil)

        FitLogIntentBridge.publishMimetiteRestEndsAt(Date().addingTimeInterval(-5))
        #expect(FitLogIntentBridge.loadMimetiteRestEndsAt() == nil)

        FitLogIntentBridge.queueUseThisWorkoutLastAmrapRestTime()
        #expect(FitLogIntentBridge.consumePendingUseThisWorkoutLastAmrapRestTime())
        #expect(FitLogIntentBridge.consumePendingUseThisWorkoutLastAmrapRestTime() == false)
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

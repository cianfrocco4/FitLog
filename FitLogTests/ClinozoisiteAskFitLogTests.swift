//
//  ClinozoisiteAskFitLogTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct ClinozoisiteAskFitLogTests {

    @Test func lastDropSetRestIgnoresWarmupAndWorkingWithoutSegmentsAndSkipsCardio() {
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
                            restTime: 75,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 75, reps: 8)]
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
                            setType: .dropSet,
                            dropSegments: [DropSetSegment(weight: 0, reps: 0)],
                            cardioMetrics: CardioMetrics(durationSec: 45 * 60)
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ClinozoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.inProgressWorkoutName == "Push A")
        #expect(snapshot.focusedExerciseName == "Incline Press")
        #expect(snapshot.lastDropSetRestSeconds == 75)
        #expect(snapshot.lastDropSetRestExerciseName == "Incline Press")
        #expect(snapshot.dropSetsLogged == 1)
        #expect(snapshot.canUseLastDropSetRest)
        #expect(ClinozoisiteAskFitLog.lastDropSetRestTargetSeconds(snapshot: snapshot) == 75)
        #expect(
            ClinozoisiteAskFitLog.useThisWorkoutLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute, 15 seconds."
        )
        #expect(
            ClinozoisiteAskFitLog.thisWorkoutLastDropSetRestDialog(snapshot: snapshot)
                == "Last drop set rest this workout was 1 minute, 15 seconds on Incline Press."
        )
        #expect(
            ClinozoisiteAskFitLog.thisWorkoutDropSetsLoggedDialog(snapshot: snapshot)
                == "1 drop set logged this workout."
        )
    }

    @Test func workingOnlyDoesNotBorrowWorkingRestAsDropSet() {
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
        let snapshot = ClinozoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastDropSetRestSeconds == nil)
        #expect(snapshot.dropSetsLogged == 0)
        #expect(snapshot.canUseLastDropSetRest == false)
        #expect(
            ClinozoisiteAskFitLog.useThisWorkoutLastDropSetRestDialog(snapshot: snapshot, now: now)
                == ClinozoisiteAskFitLog.noDropSetRestDialog
        )
        #expect(
            ClinozoisiteAskFitLog.thisWorkoutLastDropSetRestDialog(snapshot: snapshot)
                == ClinozoisiteAskFitLog.noDropSetRestDialog
        )
        #expect(
            ClinozoisiteAskFitLog.thisWorkoutDropSetsLoggedDialog(snapshot: snapshot)
                == ClinozoisiteAskFitLog.noDropSetsDialog
        )
    }

    @Test func warmupOnlyDoesNotBorrowWarmupRestAsDropSet() {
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
        let snapshot = ClinozoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastDropSetRestSeconds == nil)
        #expect(snapshot.dropSetsLogged == 0)
        #expect(snapshot.canUseLastDropSetRest == false)
        #expect(
            ClinozoisiteAskFitLog.thisWorkoutLastDropSetRestDialog(snapshot: snapshot)
                == ClinozoisiteAskFitLog.noDropSetRestDialog
        )
    }

    @Test func workingSetWithDropSegmentsCountsAsDropSet() {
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
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ClinozoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastDropSetRestSeconds == 80)
        #expect(snapshot.dropSetsLogged == 1)
        #expect(snapshot.canUseLastDropSetRest)
        #expect(
            ClinozoisiteAskFitLog.thisWorkoutLastDropSetRestDialog(snapshot: snapshot)
                == "Last drop set rest this workout was 1 minute, 20 seconds on Bench Press."
        )
    }

    @Test func laterDropSetRestBeatsEarlierOnAnyRow() {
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
                            setType: .dropSet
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
                            setType: .dropSet
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ClinozoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastDropSetRestSeconds == 90)
        #expect(snapshot.lastDropSetRestExerciseName == "Incline Press")
        #expect(snapshot.dropSetsLogged == 2)
        #expect(
            ClinozoisiteAskFitLog.thisWorkoutLastDropSetRestDialog(snapshot: snapshot)
                == "Last drop set rest this workout was 1 minute, 30 seconds on Incline Press."
        )
        #expect(
            ClinozoisiteAskFitLog.useThisWorkoutLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute, 30 seconds."
        )
        #expect(
            ClinozoisiteAskFitLog.thisWorkoutDropSetsLoggedDialog(snapshot: snapshot)
                == "2 drop sets logged this workout."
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
                            reps: 8,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .dropSet
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let idle = ClinozoisiteAskFitLog.querySnapshot(inProgress: live, restEndsAt: nil, now: now)
        #expect(idle.canUseLastDropSetRest == false)
        #expect(
            ClinozoisiteAskFitLog.useThisWorkoutLastDropSetRestDialog(snapshot: idle, now: now)
                == ClinozoisiteAskFitLog.noRestTimerDialog
        )
        #expect(
            ClinozoisiteAskFitLog.thisWorkoutLastDropSetRestDialog(snapshot: idle)
                == "Last drop set rest this workout was 1 minute, 30 seconds on Bench Press."
        )
        #expect(
            ClinozoisiteAskFitLog.thisWorkoutDropSetsLoggedDialog(snapshot: idle)
                == "1 drop set logged this workout."
        )

        let expired = ClinozoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(-5),
            now: now
        )
        #expect(expired.canUseLastDropSetRest == false)
        #expect(
            ClinozoisiteAskFitLog.useThisWorkoutLastDropSetRestDialog(snapshot: expired, now: now)
                == ClinozoisiteAskFitLog.noRestTimerDialog
        )
    }

    @Test func remainingOneSecondCanUseLastDropSetRestWithoutStartingRest() {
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
                            restTime: 210,
                            timestamp: Date(),
                            setType: .dropSet
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ClinozoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(1),
            now: now
        )
        #expect(snapshot.canUseLastDropSetRest)
        #expect(ClinozoisiteAskFitLog.lastDropSetRestTargetSeconds(snapshot: snapshot) == 210)
        #expect(
            ClinozoisiteAskFitLog.useThisWorkoutLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Rest now 3 minutes, 30 seconds."
        )
    }

    @Test func dropSetRestAboveCapStopsAtTenMinutesAndDoesNotSkip() {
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
                            restTime: 900,
                            timestamp: Date(),
                            setType: .dropSet
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ClinozoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastDropSetRestSeconds == 900)
        #expect(ClinozoisiteAskFitLog.lastDropSetRestTargetSeconds(snapshot: snapshot) == 600)
        #expect(
            ClinozoisiteAskFitLog.useThisWorkoutLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Rest now 10 minutes."
        )
        #expect(snapshot.canUseLastDropSetRest)
    }

    @Test func zeroDropSetRestSkipsThatSetForRestButStillCountsTheSet() {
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
                            restTime: 60,
                            timestamp: Date().addingTimeInterval(-20),
                            setType: .dropSet
                        ),
                        LoggedSet(
                            id: UUID(),
                            weight: 155,
                            reps: 8,
                            restTime: 0,
                            timestamp: Date(),
                            setType: .dropSet
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ClinozoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.lastDropSetRestSeconds == 60)
        #expect(snapshot.dropSetsLogged == 2)
        #expect(ClinozoisiteAskFitLog.lastDropSetRestTargetSeconds(snapshot: snapshot) == 60)
        #expect(
            ClinozoisiteAskFitLog.useThisWorkoutLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute."
        )
        #expect(
            ClinozoisiteAskFitLog.thisWorkoutDropSetsLoggedDialog(snapshot: snapshot)
                == "2 drop sets logged this workout."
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
                            reps: 8,
                            restTime: 75,
                            timestamp: Date(),
                            setType: .dropSet
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let finishedSnapshot = ClinozoisiteAskFitLog.querySnapshot(
            inProgress: finished,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(finishedSnapshot.inProgressWorkoutName == nil)
        #expect(finishedSnapshot.canUseLastDropSetRest == false)
        #expect(
            ClinozoisiteAskFitLog.useThisWorkoutLastDropSetRestDialog(snapshot: finishedSnapshot, now: now)
                == ClinozoisiteAskFitLog.noInProgressDialog
        )
        #expect(
            ClinozoisiteAskFitLog.thisWorkoutLastDropSetRestDialog(snapshot: finishedSnapshot)
                == ClinozoisiteAskFitLog.noInProgressDialog
        )
        #expect(
            ClinozoisiteAskFitLog.thisWorkoutDropSetsLoggedDialog(snapshot: finishedSnapshot)
                == ClinozoisiteAskFitLog.noInProgressDialog
        )

        let missing = ClinozoisiteAskFitLog.querySnapshot(inProgress: nil, restEndsAt: nil)
        #expect(
            ClinozoisiteAskFitLog.thisWorkoutDropSetsLoggedDialog(snapshot: missing)
                == ClinozoisiteAskFitLog.noInProgressDialog
        )
    }

    @Test func openPlaceholderDoesNotInventDropSetRestFromTheSlot() {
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
                            reps: 8,
                            restTime: 90,
                            timestamp: Date(),
                            setType: .dropSet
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
        let snapshot = ClinozoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.hasOpenPlaceholder)
        #expect(snapshot.lastDropSetRestSeconds == nil)
        #expect(snapshot.dropSetsLogged == 0)
        #expect(snapshot.canUseLastDropSetRest == false)
        #expect(
            ClinozoisiteAskFitLog.thisWorkoutLastDropSetRestDialog(snapshot: snapshot)
                == "Push A still has an open slot."
        )
        #expect(
            ClinozoisiteAskFitLog.useThisWorkoutLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Push A still has an open slot."
        )
        #expect(
            ClinozoisiteAskFitLog.thisWorkoutDropSetsLoggedDialog(snapshot: snapshot)
                == "Push A still has an open slot."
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
                            restTime: 75,
                            timestamp: Date(),
                            setType: .dropSet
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
        let snapshot = ClinozoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.isReadyToFinish == false)
        #expect(snapshot.canUseLastDropSetRest)
        #expect(snapshot.dropSetsLogged == 1)
        #expect(
            ClinozoisiteAskFitLog.thisWorkoutDropSetsLoggedDialog(snapshot: snapshot)
                == "1 drop set logged this workout."
        )
        #expect(
            ClinozoisiteAskFitLog.useThisWorkoutLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Rest now 1 minute, 15 seconds."
        )
    }

    @Test func noFocusDoesNotBlockThisWorkoutDropSetRest() {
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
                            reps: 8,
                            restTime: 50,
                            timestamp: Date(),
                            setType: .dropSet
                        )
                    ]
                )
            ]
        )
        let now = Date()
        let snapshot = ClinozoisiteAskFitLog.querySnapshot(
            inProgress: live,
            restEndsAt: now.addingTimeInterval(40),
            now: now
        )
        #expect(snapshot.focusedExerciseName == nil)
        #expect(snapshot.canUseLastDropSetRest)
        #expect(snapshot.lastDropSetRestSeconds == 50)
        #expect(
            ClinozoisiteAskFitLog.useThisWorkoutLastDropSetRestDialog(snapshot: snapshot, now: now)
                == "Rest now 50 seconds."
        )
    }

    @Test func clinozoisiteSessionSnapshotRoundTripsThroughIntentBridge() {
        let original = FitLogIntentBridge.ClinozoisiteSessionSnapshot(
            inProgressWorkoutName: "Push A",
            focusedExerciseName: "Bench Press",
            focusedIsIncomplete: true,
            lastDropSetRestSeconds: 40,
            lastDropSetRestExerciseName: "Bench Press",
            dropSetsLogged: 2,
            canUseLastDropSetRest: true,
            restEndsAtEpoch: 1_700_000_090,
            hasOpenPlaceholder: false,
            isReadyToFinish: false
        )
        FitLogIntentBridge.publishClinozoisiteSessionSnapshot(original)
        let loaded = FitLogIntentBridge.loadClinozoisiteSessionSnapshot()
        #expect(loaded == original)

        let restEnds = Date(timeIntervalSince1970: Date().timeIntervalSince1970 + 45)
        FitLogIntentBridge.publishClinozoisiteRestEndsAt(restEnds)
        let loadedRest = FitLogIntentBridge.loadClinozoisiteRestEndsAt()
        #expect(loadedRest != nil)
        #expect(ClinozoisiteAskFitLog.remainingRestSeconds(restEndsAt: loadedRest) != nil)

        FitLogIntentBridge.publishClinozoisiteRestEndsAt(Date().addingTimeInterval(-5))
        #expect(FitLogIntentBridge.loadClinozoisiteRestEndsAt() == nil)

        FitLogIntentBridge.queueUseThisWorkoutLastDropSetRestTime()
        #expect(FitLogIntentBridge.consumePendingUseThisWorkoutLastDropSetRestTime())
        #expect(FitLogIntentBridge.consumePendingUseThisWorkoutLastDropSetRestTime() == false)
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

//
//  ActiveWorkoutAutoDoneTests.swift
//  FitLogTests
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite @MainActor
struct ActiveWorkoutAutoDoneTests {

    @Test func logSet_outOfOrder_doesNotCompletePreviousPrimary() throws {
        let fixture = try makeFourExerciseFixture()
        fixture.vm.currentSession = fixture.session

        let firstId = fixture.exerciseIds[0]
        let thirdId = fixture.exerciseIds[2]

        #expect(fixture.vm.logSet(exerciseIndex: 2, weight: 100, reps: 8, restTime: 90, setType: .working))

        let session = try #require(fixture.vm.currentSession)
        #expect(session.completedExerciseIds.contains(firstId) == false)
        #expect(session.completedExerciseIds.contains(thirdId) == false)
        #expect(session.activeExerciseIds.first == thirdId)
        #expect(session.exerciseLogs[2].workingSetCount == 1)
    }

    @Test func autoAdvancePlanner_armsPendingUntilRestEnds_atRecommendedSets() {
        let logId = UUID()
        let effect = ActiveWorkoutAutoAdvancePlanner.effectAfterWorkingSetCountChange(
            logId: logId,
            oldCount: 2,
            newCount: 3,
            recommendedSets: 3,
            isAutoAdvanceHeld: false,
            isSlotPlaceholder: false,
            isSupersetLoggingContext: false,
            isRestCountdownActive: true,
            pendingAutoAdvanceLogId: nil
        )
        #expect(effect == .armPendingUntilRestEnds(logId: logId))
    }

    @Test func autoAdvancePlanner_doesNotFinishBeforeRecommendedSetCount() {
        let logId = UUID()
        let effect = ActiveWorkoutAutoAdvancePlanner.effectAfterWorkingSetCountChange(
            logId: logId,
            oldCount: 1,
            newCount: 2,
            recommendedSets: 3,
            isAutoAdvanceHeld: false,
            isSlotPlaceholder: false,
            isSupersetLoggingContext: false,
            isRestCountdownActive: false,
            pendingAutoAdvanceLogId: nil
        )
        #expect(effect == .none)
    }

    @Test func autoDoneUndo_defersWhileSetUndoIsActive() {
        #expect(ActiveWorkoutAutoDoneUndoQueue.shouldDeferForActiveSetUndo(pendingSetUndoPresent: true))
        #expect(!ActiveWorkoutAutoDoneUndoQueue.shouldDeferForActiveSetUndo(pendingSetUndoPresent: false))
    }

    @Test func deferredAutoDone_skippedAfterTriggeringSetUndoed() {
        #expect(
            !ActiveWorkoutAutoDoneUndoQueue.shouldStillOfferDeferredAutoDoneUndo(
                exerciseIsCompleted: false,
                triggeringLoggedSetStillPresent: true
            )
        )
        #expect(
            !ActiveWorkoutAutoDoneUndoQueue.shouldStillOfferDeferredAutoDoneUndo(
                exerciseIsCompleted: true,
                triggeringLoggedSetStillPresent: false
            )
        )
        #expect(
            ActiveWorkoutAutoDoneUndoQueue.shouldStillOfferDeferredAutoDoneUndo(
                exerciseIsCompleted: true,
                triggeringLoggedSetStillPresent: true
            )
        )
    }

    @Test func autoDoneUndo_discardsDeferredToastWhenExerciseIsNoLongerCompleted() {
        #expect(
            ActiveWorkoutAutoDoneUndoQueue.deferredFlushAction(
                deferredQueueCount: 1,
                pendingSetUndoPresent: false,
                pendingAutoDoneUndoPresent: false,
                headDeferredStillApplies: false
            ) == .discard
        )
    }

    @Test func autoDoneUndo_waitsToFlushDeferredToastWhileAnotherUndoIsVisible() {
        #expect(
            ActiveWorkoutAutoDoneUndoQueue.deferredFlushAction(
                deferredQueueCount: 1,
                pendingSetUndoPresent: true,
                pendingAutoDoneUndoPresent: false,
                headDeferredStillApplies: true
            ) == .wait
        )
        #expect(
            ActiveWorkoutAutoDoneUndoQueue.deferredFlushAction(
                deferredQueueCount: 1,
                pendingSetUndoPresent: false,
                pendingAutoDoneUndoPresent: true,
                headDeferredStillApplies: true
            ) == .wait
        )
    }

    @Test func autoDoneUndo_presentsDeferredToastWhenIdleAndExerciseStillCompleted() {
        #expect(
            ActiveWorkoutAutoDoneUndoQueue.deferredFlushAction(
                deferredQueueCount: 1,
                pendingSetUndoPresent: false,
                pendingAutoDoneUndoPresent: false,
                headDeferredStillApplies: true
            ) == .present
        )
        #expect(
            ActiveWorkoutAutoDoneUndoQueue.deferredFlushAction(
                deferredQueueCount: 0,
                pendingSetUndoPresent: false,
                pendingAutoDoneUndoPresent: false,
                headDeferredStillApplies: true
            ) == .none
        )
    }

    @Test func deferredAutoDoneUndoQueue_fifoKeepsFirstDeferredWhenSecondEnqueuesWhileSetUndoVisible() {
        let exerciseA = UUID()
        let exerciseB = UUID()
        let setA = UUID()
        let setB = UUID()
        var queue: [ActiveWorkoutAutoDoneUndoQueue.DeferredEntry] = []
        queue = ActiveWorkoutAutoDoneUndoQueue.enqueueDeferred(
            queue,
            entry: ActiveWorkoutAutoDoneUndoQueue.DeferredEntry(
                exerciseId: exerciseA,
                triggeringLoggedSetId: setA
            )
        )
        queue = ActiveWorkoutAutoDoneUndoQueue.enqueueDeferred(
            queue,
            entry: ActiveWorkoutAutoDoneUndoQueue.DeferredEntry(
                exerciseId: exerciseB,
                triggeringLoggedSetId: setB
            )
        )
        #expect(queue.count == 2)
        #expect(queue[0].exerciseId == exerciseA)
        #expect(queue[0].triggeringLoggedSetId == setA)
        #expect(queue[1].exerciseId == exerciseB)
        let flushA = ActiveWorkoutAutoDoneUndoQueue.deferredFlushAction(
            deferredQueueCount: queue.count,
            pendingSetUndoPresent: false,
            pendingAutoDoneUndoPresent: false,
            headDeferredStillApplies: ActiveWorkoutAutoDoneUndoQueue.shouldStillOfferDeferredAutoDoneUndo(
                exerciseIsCompleted: true,
                triggeringLoggedSetStillPresent: true
            )
        )
        #expect(flushA == .present)
        queue.removeFirst()
        #expect(queue.first?.exerciseId == exerciseB)
    }

    @Test func revertAutoDone_whenTriggeringSetDeletedAndBelowRecommended() {
        #expect(
            ActiveWorkoutAutoDoneUndoQueue.shouldRevertAutoDoneAfterTriggeringSetRemoved(
                exerciseIsCompleted: true,
                workingSetCount: 2,
                recommendedSets: 3,
                deletedSetWasAutoDoneTrigger: true
            )
        )
        #expect(
            !ActiveWorkoutAutoDoneUndoQueue.shouldRevertAutoDoneAfterTriggeringSetRemoved(
                exerciseIsCompleted: true,
                workingSetCount: 3,
                recommendedSets: 3,
                deletedSetWasAutoDoneTrigger: true
            )
        )
        #expect(
            !ActiveWorkoutAutoDoneUndoQueue.shouldRevertAutoDoneAfterTriggeringSetRemoved(
                exerciseIsCompleted: true,
                workingSetCount: 2,
                recommendedSets: 3,
                deletedSetWasAutoDoneTrigger: false
            )
        )
    }

    @Test func lastProgressSetId_ignoresWarmupLoggedAfterWorkingSets() {
        let workingId = UUID()
        let warmupId = UUID()
        var log = ExerciseLog(
            id: UUID(),
            workoutExercise: WorkoutExercise(
                id: UUID(),
                resolution: .concrete(ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: "Press")),
                recommendedSets: 3,
                recommendedReps: "8"
            ),
            loggedSets: [
                LoggedSet(id: workingId, weight: 100, reps: 8, restTime: 90, timestamp: Date(), setType: .working),
                LoggedSet(id: warmupId, weight: 45, reps: 10, restTime: 90, timestamp: Date(), setType: .warmup)
            ]
        )
        #expect(log.lastProgressSetId == workingId)
    }

    @Test func restoreDeletedTriggeringSet_keepsPreDeletePrimaryExercise() throws {
        let container = try makeInMemoryContainer()
        let dm = DataManager(modelContainer: container)
        let vm = CurrentWorkoutSessionViewModel(dataManager: dm)
        let exerciseA = UUID()
        let exerciseB = UUID()
        let weA = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: exerciseA, nameAtTimeOfLog: "A")),
            recommendedSets: 3,
            recommendedReps: "8"
        )
        let weB = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: exerciseB, nameAtTimeOfLog: "B")),
            recommendedSets: 3,
            recommendedReps: "8"
        )
        vm.currentSession = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Session", exercises: [weA, weB]),
            startTime: Date(),
            exerciseLogs: [
                ExerciseLog(id: UUID(), workoutExercise: weA, loggedSets: []),
                ExerciseLog(id: UUID(), workoutExercise: weB, loggedSets: [])
            ],
            activeExerciseIds: [exerciseA, exerciseB]
        )
        for _ in 0..<3 {
            #expect(vm.logSet(exerciseIndex: 0, weight: 100, reps: 8, restTime: 0, setType: .working))
        }
        vm.markExerciseCompleted(exerciseId: exerciseA)
        vm.setPrimaryExercise(exerciseId: exerciseB)
        let activeBeforeDelete = try #require(vm.currentSession?.activeExerciseIds)
        #expect(activeBeforeDelete.first == exerciseB)
        let lastId = try #require(vm.currentSession?.exerciseLogs[0].lastProgressSetId)
        vm.deleteSet(id: lastId)
        vm.reconcileAutoDoneAfterDeletingTriggeringSet(
            exerciseId: exerciseA,
            workingSetCount: 2,
            recommendedSets: 3,
            deletedSetWasAutoDoneTrigger: true
        )
        vm.insertLoggedSet(
            LoggedSet(id: lastId, weight: 100, reps: 8, restTime: 90, timestamp: Date(), setType: .working),
            exerciseIndex: 0,
            at: 2
        )
        vm.reconcileAutoDoneAfterRestoringDeletedTriggeringSet(
            exerciseId: exerciseA,
            workingSetCount: 3,
            recommendedSets: 3
        )
        let sessionAfter = try #require(vm.currentSession)
        vm.restoreWorkoutRound(
            activeExerciseIds: activeBeforeDelete,
            completedExerciseIds: sessionAfter.completedExerciseIds,
            supersetTagsByLogId: [:]
        )
        let restored = try #require(vm.currentSession)
        #expect(restored.activeExerciseIds == activeBeforeDelete)
        #expect(restored.completedExerciseIds.contains(exerciseA))
    }

    @Test func restoreDeletedTriggeringSet_reappliesAutoDoneCompletion() throws {
        let fixture = try makeSingleExerciseFixture(recommendedSets: 3)
        fixture.vm.currentSession = fixture.session
        let exerciseId = fixture.exerciseId
        for _ in 0..<3 {
            #expect(fixture.vm.logSet(exerciseIndex: 0, weight: 100, reps: 8, restTime: 0, setType: .working))
        }
        fixture.vm.markExerciseCompleted(exerciseId: exerciseId)
        let lastId = try #require(fixture.vm.currentSession?.exerciseLogs[0].lastProgressSetId)
        fixture.vm.deleteSet(id: lastId)
        fixture.vm.reconcileAutoDoneAfterDeletingTriggeringSet(
            exerciseId: exerciseId,
            workingSetCount: 2,
            recommendedSets: 3,
            deletedSetWasAutoDoneTrigger: true
        )
        fixture.vm.insertLoggedSet(
            LoggedSet(id: lastId, weight: 100, reps: 8, restTime: 90, timestamp: Date(), setType: .working),
            exerciseIndex: 0,
            at: 2
        )
        fixture.vm.reconcileAutoDoneAfterRestoringDeletedTriggeringSet(
            exerciseId: exerciseId,
            workingSetCount: 3,
            recommendedSets: 3
        )
        let session = try #require(fixture.vm.currentSession)
        #expect(session.completedExerciseIds.contains(exerciseId))
    }

    @Test func deleteTriggeringSet_revertsCompletionWhenBelowRecommended() throws {
        let fixture = try makeSingleExerciseFixture(recommendedSets: 3)
        fixture.vm.currentSession = fixture.session
        let exerciseId = fixture.exerciseId
        for _ in 0..<3 {
            #expect(fixture.vm.logSet(exerciseIndex: 0, weight: 100, reps: 8, restTime: 0, setType: .working))
        }
        fixture.vm.markExerciseCompleted(exerciseId: exerciseId)
        let sessionBefore = try #require(fixture.vm.currentSession)
        #expect(sessionBefore.completedExerciseIds.contains(exerciseId))
        let lastSetId = try #require(sessionBefore.exerciseLogs[0].loggedSets.last?.id)
        fixture.vm.deleteSet(id: lastSetId)
        let mid = try #require(fixture.vm.currentSession)
        fixture.vm.reconcileAutoDoneAfterDeletingTriggeringSet(
            exerciseId: exerciseId,
            workingSetCount: mid.exerciseLogs[0].workingSetCount,
            recommendedSets: 3,
            deletedSetWasAutoDoneTrigger: true
        )
        let sessionAfter = try #require(fixture.vm.currentSession)
        #expect(sessionAfter.exerciseLogs[0].workingSetCount == 2)
        #expect(!sessionAfter.completedExerciseIds.contains(exerciseId))
    }

    @Test func autoAdvancePlanner_noAutoDoneWhenNoRecommendedSetCount() {
        let logId = UUID()
        let effect = ActiveWorkoutAutoAdvancePlanner.effectAfterWorkingSetCountChange(
            logId: logId,
            oldCount: 0,
            newCount: 1,
            recommendedSets: 0,
            isAutoAdvanceHeld: false,
            isSlotPlaceholder: false,
            isSupersetLoggingContext: false,
            isRestCountdownActive: false,
            pendingAutoAdvanceLogId: nil
        )
        #expect(effect == .none)
    }

    @Test func autoAdvancePlanner_supersetContextExcludesPerExerciseAutoDone() {
        let logId = UUID()
        let effect = ActiveWorkoutAutoAdvancePlanner.effectAfterWorkingSetCountChange(
            logId: logId,
            oldCount: 2,
            newCount: 3,
            recommendedSets: 3,
            isAutoAdvanceHeld: false,
            isSlotPlaceholder: false,
            isSupersetLoggingContext: true,
            isRestCountdownActive: false,
            pendingAutoAdvanceLogId: nil
        )
        #expect(effect == .none)
    }

    @Test func manualReopen_loggingSameWorkingSetCountDoesNotReAutoDone() throws {
        let fixture = try makeSingleExerciseFixture(recommendedSets: 3)
        fixture.vm.currentSession = fixture.session
        let exerciseId = fixture.exerciseId
        for _ in 0..<3 {
            #expect(fixture.vm.logSet(exerciseIndex: 0, weight: 100, reps: 8, restTime: 0, setType: .working))
        }
        fixture.vm.markExerciseCompleted(exerciseId: exerciseId)
        fixture.vm.markExerciseNotCompleted(exerciseId: exerciseId)
        let logId = try #require(fixture.vm.currentSession?.exerciseLogs[0].id)
        let atRecommended = ActiveWorkoutAutoAdvancePlanner.effectAfterWorkingSetCountChange(
            logId: logId,
            oldCount: 3,
            newCount: 3,
            recommendedSets: 3,
            isAutoAdvanceHeld: false,
            isSlotPlaceholder: false,
            isSupersetLoggingContext: false,
            isRestCountdownActive: false,
            pendingAutoAdvanceLogId: nil
        )
        #expect(atRecommended == .none)
    }

    @Test func manualReopen_loggingExtraWorkingSetCanAutoDoneAgain() throws {
        let fixture = try makeSingleExerciseFixture(recommendedSets: 3)
        fixture.vm.currentSession = fixture.session
        let exerciseId = fixture.exerciseId
        for _ in 0..<3 {
            #expect(fixture.vm.logSet(exerciseIndex: 0, weight: 100, reps: 8, restTime: 0, setType: .working))
        }
        fixture.vm.markExerciseCompleted(exerciseId: exerciseId)
        fixture.vm.markExerciseNotCompleted(exerciseId: exerciseId)
        #expect(fixture.vm.logSet(exerciseIndex: 0, weight: 100, reps: 8, restTime: 0, setType: .working))
        let logId = try #require(fixture.vm.currentSession?.exerciseLogs[0].id)
        let extraSet = ActiveWorkoutAutoAdvancePlanner.effectAfterWorkingSetCountChange(
            logId: logId,
            oldCount: 3,
            newCount: 4,
            recommendedSets: 3,
            isAutoAdvanceHeld: false,
            isSlotPlaceholder: false,
            isSupersetLoggingContext: false,
            isRestCountdownActive: false,
            pendingAutoAdvanceLogId: nil
        )
        #expect(extraSet == .finishNow(logId: logId))
    }

    @Test func autoDoneToast_usesMarkedDoneCopyWithUndo() {
        let resolved = ActiveWorkoutToastArbitration.resolve(
            undoTitle: ActiveWorkoutExerciseAutoDoneCopy.markedDoneTitle,
            personalRecordTitle: nil
        )
        #expect(resolved?.title == "Marked done")
        #expect(resolved?.showsUndo == true)
    }

    @Test func markExerciseNotCompleted_manualReopenAfterAutoDone() throws {
        let container = try makeInMemoryContainer()
        let dm = DataManager(modelContainer: container)
        let vm = CurrentWorkoutSessionViewModel(dataManager: dm)
        let exerciseId = UUID()
        let we = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: exerciseId, nameAtTimeOfLog: "Press")),
            recommendedSets: 3,
            recommendedReps: "8"
        )
        vm.currentSession = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Upper", exercises: [we]),
            startTime: Date(),
            exerciseLogs: [ExerciseLog(id: UUID(), workoutExercise: we, loggedSets: [])],
            activeExerciseIds: [exerciseId],
            completedExerciseIds: [exerciseId]
        )

        vm.markExerciseNotCompleted(exerciseId: exerciseId)

        let session = try #require(vm.currentSession)
        #expect(session.completedExerciseIds.contains(exerciseId) == false)
    }

    @Test func logSet_outOfOrder_threeSetsOnThirdExercise_onlyThirdCanComplete() throws {
        let fixture = try makeFourExerciseFixture()
        fixture.vm.currentSession = fixture.session
        let firstId = fixture.exerciseIds[0]
        let thirdId = fixture.exerciseIds[2]

        for _ in 0..<3 {
            #expect(fixture.vm.logSet(exerciseIndex: 2, weight: 100, reps: 8, restTime: 0, setType: .working))
        }

        let session = try #require(fixture.vm.currentSession)
        #expect(session.exerciseLogs[2].workingSetCount == 3)
        #expect(session.completedExerciseIds.contains(firstId) == false)
        #expect(session.completedExerciseIds.contains(thirdId) == false)
    }

    private struct Fixture {
        let dm: DataManager
        let vm: CurrentWorkoutSessionViewModel
        let session: WorkoutSession
        let exerciseIds: [UUID]
    }

    private struct SingleExerciseFixture {
        let dm: DataManager
        let vm: CurrentWorkoutSessionViewModel
        let session: WorkoutSession
        let exerciseId: UUID
    }

    private func makeSingleExerciseFixture(recommendedSets: Int) throws -> SingleExerciseFixture {
        let container = try makeInMemoryContainer()
        let dm = DataManager(modelContainer: container)
        let vm = CurrentWorkoutSessionViewModel(dataManager: dm)
        let exerciseId = UUID()
        let we = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(
                ExerciseSnapshot(exerciseId: exerciseId, nameAtTimeOfLog: "Press")
            ),
            recommendedSets: recommendedSets,
            recommendedReps: "8"
        )
        let session = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Session", exercises: [we]),
            startTime: Date(),
            exerciseLogs: [ExerciseLog(id: UUID(), workoutExercise: we, loggedSets: [])],
            activeExerciseIds: [exerciseId]
        )
        return SingleExerciseFixture(dm: dm, vm: vm, session: session, exerciseId: exerciseId)
    }

    private func makeFourExerciseFixture() throws -> Fixture {
        let container = try makeInMemoryContainer()
        let dm = DataManager(modelContainer: container)
        let vm = CurrentWorkoutSessionViewModel(dataManager: dm)
        var exerciseIds: [UUID] = []
        var workoutExercises: [WorkoutExercise] = []
        var logs: [ExerciseLog] = []
        for index in 1...4 {
            let exerciseId = UUID()
            exerciseIds.append(exerciseId)
            let we = WorkoutExercise(
                id: UUID(),
                resolution: .concrete(
                    ExerciseSnapshot(exerciseId: exerciseId, nameAtTimeOfLog: "Exercise \(index)")
                ),
                recommendedSets: 3,
                recommendedReps: "8"
            )
            workoutExercises.append(we)
            logs.append(ExerciseLog(id: UUID(), workoutExercise: we, loggedSets: []))
        }
        let session = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Session", exercises: workoutExercises),
            startTime: Date(),
            exerciseLogs: logs,
            activeExerciseIds: [exerciseIds[0]]
        )
        return Fixture(dm: dm, vm: vm, session: session, exerciseIds: exerciseIds)
    }

    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [config])
    }
}
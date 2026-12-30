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
                hasDeferredAutoDone: true,
                pendingSetUndoPresent: false,
                pendingAutoDoneUndoPresent: false,
                deferredAutoDoneStillApplies: false
            ) == .discard
        )
    }

    @Test func autoDoneUndo_waitsToFlushDeferredToastWhileAnotherUndoIsVisible() {
        #expect(
            ActiveWorkoutAutoDoneUndoQueue.deferredFlushAction(
                hasDeferredAutoDone: true,
                pendingSetUndoPresent: true,
                pendingAutoDoneUndoPresent: false,
                deferredAutoDoneStillApplies: true
            ) == .wait
        )
        #expect(
            ActiveWorkoutAutoDoneUndoQueue.deferredFlushAction(
                hasDeferredAutoDone: true,
                pendingSetUndoPresent: false,
                pendingAutoDoneUndoPresent: true,
                deferredAutoDoneStillApplies: true
            ) == .wait
        )
    }

    @Test func autoDoneUndo_presentsDeferredToastWhenIdleAndExerciseStillCompleted() {
        #expect(
            ActiveWorkoutAutoDoneUndoQueue.deferredFlushAction(
                hasDeferredAutoDone: true,
                pendingSetUndoPresent: false,
                pendingAutoDoneUndoPresent: false,
                deferredAutoDoneStillApplies: true
            ) == .present
        )
        #expect(
            ActiveWorkoutAutoDoneUndoQueue.deferredFlushAction(
                hasDeferredAutoDone: false,
                pendingSetUndoPresent: false,
                pendingAutoDoneUndoPresent: false,
                deferredAutoDoneStillApplies: true
            ) == .none
        )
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
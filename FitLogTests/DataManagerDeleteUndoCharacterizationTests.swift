//
//  DataManagerDeleteUndoCharacterizationTests.swift
//  FitLogTests
//
//  Pins DataManager delete and undo paths. Characterization tests record current behavior.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite(.serialized)
@MainActor
struct DataManagerDeleteUndoCharacterizationTests {

    @Test func deleteWorkout_removesFromLibraryAndCycleEntries_persists() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let keepId = dm.createWorkout(name: "Keep")
        let dropId = dm.createWorkout(name: "Drop")
        dm.setTrainingCycleWorkoutIds([keepId, dropId])

        guard let drop = dm.workout(id: dropId) else {
            Issue.record("Expected Drop workout")
            return
        }
        dm.deleteWorkout(drop)

        #expect(dm.userWorkouts.map(\.id) == [keepId])
        #expect(dm.trainingProgram.cycleEntries == [.workout(keepId)])

        let reloaded = DataManager(modelContainer: container)
        #expect(reloaded.userWorkouts.map(\.id) == [keepId])
        #expect(reloaded.trainingProgram.cycleEntries == [.workout(keepId)])
        #expect(reloaded.workout(id: dropId) == nil)
    }

    @Test func deleteExerciseReturningSnapshot_thenRestore_restoresIndexAndTemplateSlotMapping() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let bench = dm.addNewExercise(name: "Undo Bench", description: "", muscles: [.chest])
        let row = dm.addNewExercise(name: "Undo Row", description: "", muscles: [.lats])
        let workoutId = dm.createWorkout(name: "Undo Upper")
        guard var workout = dm.workout(id: workoutId) else {
            Issue.record("Expected Undo Upper workout")
            return
        }
        let first = dm.addExercise(
            to: workout,
            exercise: bench,
            recommendedSets: 3,
            recommendedReps: "5",
            configurationFields: [],
            recommendedConfigBySet: Array(repeating: [:], count: 3)
        )!
        workout = dm.workout(id: workoutId)!
        let second = dm.addExercise(
            to: workout,
            exercise: row,
            recommendedSets: 3,
            recommendedReps: "8",
            configurationFields: [],
            recommendedConfigBySet: Array(repeating: [:], count: 3)
        )!
        workout = dm.workout(id: workoutId)!
        let slotId = workout.templateSlotId(forWorkoutExerciseRow: first.id)
        #expect(slotId != nil)

        let snapshot = dm.deleteExerciseReturningSnapshot(from: workout, exerciseId: first.id)
        #expect(snapshot?.insertionIndex == 0)
        #expect(snapshot?.workoutExercise.id == first.id)
        #expect(snapshot?.templateSlotId == slotId)
        #expect(dm.workout(id: workoutId)?.exercises.map(\.id) == [second.id])

        dm.restoreWorkoutExercise(snapshot!)
        workout = dm.workout(id: workoutId)!
        #expect(workout.exercises.map(\.id) == [first.id, second.id])
        #expect(workout.templateSlotId(forWorkoutExerciseRow: first.id) == slotId)

        dm.restoreWorkoutExercise(snapshot!)
        #expect(dm.workout(id: workoutId)?.exercises.map(\.id) == [first.id, second.id])

        let reloaded = DataManager(modelContainer: container)
        let persisted = reloaded.workout(id: workoutId)
        #expect(persisted?.exercises.map(\.id) == [first.id, second.id])
        #expect(persisted?.templateSlotId(forWorkoutExerciseRow: first.id) == slotId)
    }

    @Test func deleteExercise_withoutUndo_persists() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let bench = dm.addNewExercise(name: "Delete Bench", description: "", muscles: [.chest])
        let workoutId = dm.createWorkout(name: "Delete Upper")
        let workout = dm.workout(id: workoutId)!
        let row = dm.addExercise(
            to: workout,
            exercise: bench,
            recommendedSets: 3,
            recommendedReps: "5",
            configurationFields: [],
            recommendedConfigBySet: Array(repeating: [:], count: 3)
        )!

        dm.deleteExercise(from: dm.workout(id: workoutId)!, exerciseId: row.id)
        #expect(dm.workout(id: workoutId)?.exercises.isEmpty == true)

        let reloaded = DataManager(modelContainer: container)
        #expect(reloaded.workout(id: workoutId)?.exercises.isEmpty == true)
    }

    @Test func deleteCompletedSession_thenRestoreCompletedSession_persistsBoth() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let session = DataManagerTestSupport.completedSession(
            workout: Workout(id: UUID(), name: "History", exercises: []),
            startTime: Date(timeIntervalSince1970: 1_800_000_400)
        )
        dm.appendCompletedSession(session)
        #expect(dm.deleteCompletedSession(id: session.id))
        #expect(dm.completedSessions.isEmpty)

        let afterDelete = DataManager(modelContainer: container)
        #expect(afterDelete.completedSessions.isEmpty)

        #expect(afterDelete.restoreCompletedSession(session))
        #expect(afterDelete.completedSessions.map(\.id) == [session.id])
        #expect(afterDelete.restoreCompletedSession(session))
        #expect(afterDelete.completedSessions.count == 1)

        let afterRestore = DataManager(modelContainer: container)
        #expect(afterRestore.completedSessions.map(\.id) == [session.id])
    }

    @Test func deleteGlobalExercise_removesConcreteRowsAndClearsFlexibleDefaults_andDisplayName() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let custom = dm.addNewExercise(name: "Doomed Lift", description: "", muscles: [.chest])
        dm.setLocalExerciseDisplayName(for: custom.id, customName: "Doomed Alias")

        let concreteWorkoutId = dm.createWorkout(name: "Concrete Day")
        var concreteWorkout = dm.workout(id: concreteWorkoutId)!
        let concreteRow = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(from: custom)),
            recommendedSets: 3,
            recommendedReps: "5"
        )
        concreteWorkout.exercises = [concreteRow]
        dm.updateWorkout(concreteWorkout)

        let slot = TemplateSlot(
            label: "Press",
            targetedMuscles: [.chest],
            defaultExerciseId: custom.id
        )
        let flexId = dm.createWorkoutWithFlexibleSlots(name: "Flex Day", slots: [slot])

        dm.deleteGlobalExercise(custom)

        #expect(dm.globalExercises.contains(where: { $0.id == custom.id }) == false)
        #expect(!dm.hasLocalDisplayName(for: custom.id))
        #expect(dm.workout(id: concreteWorkoutId)?.exercises.isEmpty == true)
        if case .flexible(let blueprint) = dm.workout(id: flexId)?.exercises.first?.resolution {
            #expect(blueprint.defaultExerciseId == nil)
        } else {
            Issue.record("Expected flexible slot to remain after deleting its default exercise")
        }

        let reloaded = DataManager(modelContainer: container)
        #expect(reloaded.globalExercises.contains(where: { $0.id == custom.id }) == false)
        #expect(!reloaded.hasLocalDisplayName(for: custom.id))
        #expect(reloaded.workout(id: concreteWorkoutId)?.exercises.isEmpty == true)
        if case .flexible(let blueprint) = reloaded.workout(id: flexId)?.exercises.first?.resolution {
            #expect(blueprint.defaultExerciseId == nil)
        } else {
            Issue.record("Expected flexible default to stay cleared after reload")
        }
    }

    @Test func deleteWorkout_andDeleteSession_unknownIds_areSafeNoOps() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let workoutId = dm.createWorkout(name: "Stay")
        let session = DataManagerTestSupport.completedSession(
            workout: Workout(id: workoutId, name: "Stay", exercises: []),
            startTime: Date(timeIntervalSince1970: 1_800_000_500)
        )
        dm.appendCompletedSession(session)

        dm.deleteWorkout(Workout(id: UUID(), name: "Missing", exercises: []))
        #expect(dm.deleteCompletedSession(id: UUID()))
        #expect(dm.deleteExerciseReturningSnapshot(
            from: Workout(id: UUID(), name: "Missing", exercises: []),
            exerciseId: UUID()
        ) == nil)

        #expect(dm.userWorkouts.map(\.id) == [workoutId])
        #expect(dm.completedSessions.map(\.id) == [session.id])

        let reloaded = DataManager(modelContainer: container)
        #expect(reloaded.userWorkouts.map(\.id) == [workoutId])
        #expect(reloaded.completedSessions.map(\.id) == [session.id])
    }
}

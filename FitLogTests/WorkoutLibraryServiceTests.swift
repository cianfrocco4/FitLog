//
//  WorkoutLibraryServiceTests.swift
//  FitLogTests
//
//  Direct coverage for the extracted workout-library service, plus façade
//  parity checks that DataManager forwarding stays behavior-identical.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite(.serialized)
@MainActor
struct WorkoutLibraryServiceTests {

    // MARK: - Create / lookup / unique names

    @Test func createWorkout_appendsEmptyStrengthWorkoutAndPersists() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }

        let id = harness.service.createWorkout(
            name: "Push",
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )

        #expect(harness.workouts.map(\.id) == [id])
        #expect(harness.workouts.first?.name == "Push")
        #expect(harness.workouts.first?.exercises.isEmpty == true)
        #expect(harness.store.loadWorkouts().map(\.id) == [id])
        #expect(harness.reporter.alertMessage == nil)
    }

    @Test func createCardioWorkout_appendsNamedWorkoutAndPersists() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }

        let id = harness.service.createCardioWorkout(
            name: "Zone 2",
            kind: .cardio,
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )

        #expect(harness.workouts.map(\.id) == [id])
        #expect(harness.workouts.first?.name == "Zone 2")
        #expect(harness.store.loadWorkouts().first?.name == "Zone 2")
        #expect(harness.reporter.alertMessage == nil)
    }

    @Test func workoutId_returnsMatchAndNilForUnknown() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let id = harness.createWorkout(name: "Pull")

        #expect(harness.service.workout(id: id, in: harness.workouts)?.name == "Pull")
        #expect(harness.service.workout(id: UUID(), in: harness.workouts) == nil)
    }

    @Test func uniqueWorkoutName_handlesCollisionCaseAndExclusion() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let pushId = harness.createWorkout(name: "Push")
        harness.createWorkout(name: "Push (2)")

        #expect(harness.service.uniqueWorkoutName("Push", userWorkouts: harness.workouts) == "Push (3)")
        #expect(harness.service.uniqueWorkoutName("  Legs  ", userWorkouts: harness.workouts) == "Legs")
        #expect(harness.service.uniqueWorkoutName("   ", userWorkouts: harness.workouts) == "Workout")
        #expect(harness.service.uniqueWorkoutName("push", userWorkouts: harness.workouts) == "push")
        #expect(
            harness.service.uniqueWorkoutName(
                "Push",
                excludingWorkoutId: pushId,
                userWorkouts: harness.workouts
            ) == "Push"
        )
        #expect(
            harness.service.uniqueWorkoutName(
                "Push (2)",
                excludingWorkoutId: pushId,
                userWorkouts: harness.workouts
            ) == "Push (2) (2)"
        )
    }

    // MARK: - Kind

    @Test func setWorkoutKind_andRefreshWorkoutKind_deriveFromRows() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let bench = harness.addStrengthExercise(name: "Kind Bench")
        let bike = harness.addCardioExercise(name: "Kind Bike")
        let id = harness.createWorkout(name: "Mixed")
        guard let workout = harness.service.workout(id: id, in: harness.workouts) else {
            Issue.record("Expected Mixed workout")
            return
        }

        harness.service.setWorkoutKind(
            workout,
            kind: .hybrid,
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )
        // Empty rows re-derive to strength inside saveWorkouts.
        #expect(harness.service.workout(id: id, in: harness.workouts)?.workoutKind == .strength)

        _ = harness.service.addExercise(
            to: workout,
            exercise: bench,
            recommendedSets: 3,
            recommendedReps: "5",
            configurationFields: [],
            recommendedConfigBySet: Array(repeating: [:], count: 3),
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )
        harness.service.refreshWorkoutKind(
            workoutId: id,
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )
        #expect(harness.service.workout(id: id, in: harness.workouts)?.workoutKind == .strength)

        guard let afterStrength = harness.service.workout(id: id, in: harness.workouts) else {
            Issue.record("Expected Mixed workout after adding bench")
            return
        }
        _ = harness.service.addCardioExercise(
            to: afterStrength,
            exercise: bike,
            prescription: CardioPrescription(kind: .steadyState, targetDurationSec: 1200),
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )
        harness.service.refreshWorkoutKind(
            workoutId: id,
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )
        #expect(harness.service.workout(id: id, in: harness.workouts)?.workoutKind == .hybrid)
        #expect(harness.store.loadWorkouts().first { $0.id == id }?.workoutKind == .hybrid)
    }

    // MARK: - Rename / move / delete

    @Test func renameWorkout_trimsAndIgnoresEmpty() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let id = harness.createWorkout(name: "Push")
        harness.createWorkout(name: "Pull")
        guard let workout = harness.service.workout(id: id, in: harness.workouts) else {
            Issue.record("Expected Push workout")
            return
        }

        harness.service.renameWorkout(
            workout,
            newName: "  Push Day  ",
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )
        #expect(harness.service.workout(id: id, in: harness.workouts)?.name == "Push Day")

        harness.service.renameWorkout(
            workout,
            newName: "   ",
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )
        #expect(harness.service.workout(id: id, in: harness.workouts)?.name == "Push Day")

        harness.service.renameWorkout(
            workout,
            newName: "Pull",
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )
        #expect(harness.service.workout(id: id, in: harness.workouts)?.name == "Pull (2)")
        #expect(harness.store.loadWorkouts().first { $0.id == id }?.name == "Pull (2)")
    }

    @Test func moveWorkout_reordersAndPersists() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let a = harness.createWorkout(name: "A")
        let b = harness.createWorkout(name: "B")
        let c = harness.createWorkout(name: "C")

        harness.service.moveWorkout(
            from: IndexSet(integer: 0),
            to: 3,
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )

        #expect(harness.workouts.map(\.id) == [b, c, a])
        #expect(harness.store.loadWorkouts().map(\.id) == [b, c, a])
    }

    @Test func deleteWorkout_removesLibraryRowAndPrunesCycleEntries() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let keepId = harness.createWorkout(name: "Keep")
        let dropId = harness.createWorkout(name: "Drop")
        harness.program.cycleEntries = [.workout(keepId), .workout(dropId)]
        guard let drop = harness.service.workout(id: dropId, in: harness.workouts) else {
            Issue.record("Expected Drop workout")
            return
        }

        harness.service.deleteWorkout(
            drop,
            userWorkouts: &harness.workouts,
            trainingProgram: &harness.program,
            globalExercises: harness.globalExercises,
            completedSessions: harness.sessions
        )

        #expect(harness.workouts.map(\.id) == [keepId])
        #expect(harness.program.cycleEntries == [.workout(keepId)])
        #expect(harness.store.loadWorkouts().map(\.id) == [keepId])

        harness.service.deleteWorkout(
            Workout(id: UUID(), name: "Missing", exercises: []),
            userWorkouts: &harness.workouts,
            trainingProgram: &harness.program,
            globalExercises: harness.globalExercises,
            completedSessions: harness.sessions
        )
        #expect(harness.workouts.map(\.id) == [keepId])
        #expect(harness.program.cycleEntries == [.workout(keepId)])
    }

    // MARK: - Flexible slots

    @Test func flexibleSlots_appendUpdateRemove_roundTrip() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let id = harness.createWorkout(name: "Flex Day")
        let slotA = TemplateSlot(label: "Chest", targetedMuscles: [.chest], recommendedSets: 3, recommendedReps: "8")
        let slotB = TemplateSlot(label: "Back", targetedMuscles: [.lats], recommendedSets: 4, recommendedReps: "10")

        let appendedA = harness.service.appendFlexibleSlot(
            toWorkoutId: id,
            slot: slotA,
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )
        let appendedB = harness.service.appendFlexibleSlot(
            toWorkoutId: id,
            slot: slotB,
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )
        #expect(appendedA == slotA.id)
        #expect(appendedB == slotB.id)
        #expect(
            harness.service.appendFlexibleSlot(
                toWorkoutId: UUID(),
                slot: slotA,
                userWorkouts: &harness.workouts,
                globalExercises: harness.globalExercises
            ) == nil
        )

        guard let workout = harness.service.workout(id: id, in: harness.workouts) else {
            Issue.record("Expected Flex Day workout")
            return
        }
        #expect(harness.service.flexibleSlots(from: workout).map(\.id) == [slotA.id, slotB.id])

        var updated = slotA
        updated.label = "Upper Chest"
        updated.recommendedSets = 5
        harness.service.updateFlexibleSlot(
            workoutId: id,
            slot: updated,
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )
        let afterUpdate = harness.service.workout(id: id, in: harness.workouts)!
        let slots = harness.service.flexibleSlots(from: afterUpdate)
        #expect(slots.first?.label == "Upper Chest")
        #expect(slots.first?.recommendedSets == 5)

        harness.service.removeFlexibleSlot(
            fromWorkoutId: id,
            slotId: slotB.id,
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )
        let afterRemove = harness.service.workout(id: id, in: harness.workouts)!
        #expect(harness.service.flexibleSlots(from: afterRemove).map(\.id) == [slotA.id])
        #expect(afterRemove.templateSlotIdByWorkoutExerciseId.values.contains(slotB.id) == false)
        #expect(harness.store.loadWorkouts().first { $0.id == id }?.exercises.count == 1)
    }

    // MARK: - Split builder templates

    @Test func applySplitBuilderTemplates_clampsSetsDefaultsRepsAndReordersNewFirst() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let existingId = harness.createWorkout(name: "Existing")
        let bench = harness.addStrengthExercise(name: "Split Bench")
        let row = harness.addStrengthExercise(name: "Split Row")

        let newIds = harness.service.applySplitBuilderTemplates(
            workouts: [
                (
                    templateName: "Push",
                    exercises: [
                        (exercise: bench, sets: 0, reps: "   "),
                        (exercise: row, sets: 99, reps: " 5 ")
                    ]
                ),
                (
                    templateName: "Push",
                    exercises: [
                        (exercise: bench, sets: 4, reps: "8-10")
                    ]
                )
            ],
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )

        #expect(newIds.count == 2)
        #expect(harness.workouts.map(\.id) == newIds + [existingId])
        #expect(harness.workouts.map(\.name) == ["Push", "Push (2)", "Existing"])

        let first = harness.service.workout(id: newIds[0], in: harness.workouts)!
        #expect(first.exercises.map(\.recommendedSets) == [1, 10])
        #expect(first.exercises.map(\.recommendedReps) == ["8-12", "5"])

        let second = harness.service.workout(id: newIds[1], in: harness.workouts)!
        #expect(second.exercises.map(\.recommendedSets) == [4])
        #expect(second.exercises.map(\.recommendedReps) == ["8-10"])
        #expect(harness.store.loadWorkouts().map(\.id) == newIds + [existingId])
        #expect(harness.reporter.alertMessage == nil)
    }

    // MARK: - Exercise CRUD

    @Test func addExercise_appendsFlexibleRowAndPersists() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let bench = harness.addStrengthExercise(name: "Add Bench")
        let id = harness.createWorkout(name: "Upper")
        guard let workout = harness.service.workout(id: id, in: harness.workouts) else {
            Issue.record("Expected Upper workout")
            return
        }

        let added = harness.service.addExercise(
            to: workout,
            exercise: bench,
            recommendedSets: 3,
            recommendedReps: "5",
            configurationFields: ["Grip"],
            recommendedConfigBySet: [["Grip": "Close"], ["Grip": "Close"], ["Grip": "Close"]],
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )

        #expect(added != nil)
        let stored = harness.service.workout(id: id, in: harness.workouts)!
        #expect(stored.exercises.map(\.id) == [added!.id])
        #expect(stored.templateSlotId(forWorkoutExerciseRow: added!.id) != nil)
        #expect(stored.exercises.first?.configurationFields == ["Grip"])
        if case .flexible(let blueprint) = stored.exercises.first?.resolution {
            #expect(blueprint.defaultExerciseId == bench.id)
            #expect(blueprint.label == "Add Bench")
        } else {
            Issue.record("Expected flexible slot after addExercise")
        }
        #expect(harness.store.loadWorkouts().first { $0.id == id }?.exercises.count == 1)

        #expect(
            harness.service.addExercise(
                to: Workout(id: UUID(), name: "Missing", exercises: []),
                exercise: bench,
                recommendedSets: 3,
                recommendedReps: "5",
                configurationFields: [],
                recommendedConfigBySet: [],
                userWorkouts: &harness.workouts,
                globalExercises: harness.globalExercises
            ) == nil
        )
    }

    @Test func addCardioExercise_setsPrescriptionAndIntervalCounts() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let bike = harness.addCardioExercise(name: "Add Bike")
        let id = harness.createWorkout(name: "Engine")
        guard let workout = harness.service.workout(id: id, in: harness.workouts) else {
            Issue.record("Expected Engine workout")
            return
        }

        let steady = harness.service.addCardioExercise(
            to: workout,
            exercise: bike,
            prescription: CardioPrescription(kind: .steadyState, targetDurationSec: 900),
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )
        #expect(steady?.recommendedSets == 1)
        #expect(steady?.recommendedReps == "steady")
        #expect(steady?.cardioPrescription?.kind == .steadyState)

        guard let afterSteady = harness.service.workout(id: id, in: harness.workouts) else {
            Issue.record("Expected Engine workout after steady row")
            return
        }
        let intervals = harness.service.addCardioExercise(
            to: afterSteady,
            exercise: bike,
            prescription: CardioPrescription(
                kind: .intervals,
                intervals: [
                    CardioIntervalSpec(workDurationSec: 60, restDurationSec: 30, repeatCount: 4),
                    CardioIntervalSpec(workDurationSec: 20, restDurationSec: 10, repeatCount: 2)
                ]
            ),
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )
        #expect(intervals?.recommendedSets == 6)
        #expect(intervals?.recommendedReps == "intervals")
        #expect(harness.service.workout(id: id, in: harness.workouts)?.workoutKind == .cardio)
    }

    @Test func updateCardioPrescription_rewritesKindSetsAndBlueprint() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let bike = harness.addCardioExercise(name: "Update Bike")
        let id = harness.createWorkout(name: "Engine")
        let workout = harness.service.workout(id: id, in: harness.workouts)!
        let row = harness.service.addCardioExercise(
            to: workout,
            exercise: bike,
            prescription: CardioPrescription(kind: .steadyState, targetDurationSec: 600),
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )!

        harness.service.updateCardioPrescription(
            workoutId: id,
            workoutExerciseId: row.id,
            prescription: CardioPrescription(kind: .circuit, targetDurationSec: 480),
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )

        let updated = harness.service.workout(id: id, in: harness.workouts)!.exercises.first!
        #expect(updated.cardioPrescription?.kind == .circuit)
        #expect(updated.recommendedSets == 1)
        #expect(updated.recommendedReps == "circuit")
        if case .flexible(let blueprint) = updated.resolution {
            #expect(blueprint.cardioPrescription?.kind == .circuit)
        } else {
            Issue.record("Expected flexible cardio blueprint")
        }

        harness.service.updateCardioPrescription(
            workoutId: id,
            workoutExerciseId: row.id,
            prescription: CardioPrescription(kind: .custom),
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )
        #expect(harness.service.workout(id: id, in: harness.workouts)?.exercises.first?.recommendedReps == "cardio")
    }

    @Test func moveExercise_reordersAndIgnoresNoOpDestinations() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let bench = harness.addStrengthExercise(name: "Move Bench")
        let row = harness.addStrengthExercise(name: "Move Row")
        let fly = harness.addStrengthExercise(name: "Move Fly")
        let id = harness.createWorkout(name: "Upper")
        var workout = harness.service.workout(id: id, in: harness.workouts)!
        let first = harness.service.addExercise(
            to: workout, exercise: bench, recommendedSets: 3, recommendedReps: "5",
            configurationFields: [], recommendedConfigBySet: Array(repeating: [:], count: 3),
            userWorkouts: &harness.workouts, globalExercises: harness.globalExercises
        )!
        workout = harness.service.workout(id: id, in: harness.workouts)!
        let second = harness.service.addExercise(
            to: workout, exercise: row, recommendedSets: 3, recommendedReps: "8",
            configurationFields: [], recommendedConfigBySet: Array(repeating: [:], count: 3),
            userWorkouts: &harness.workouts, globalExercises: harness.globalExercises
        )!
        workout = harness.service.workout(id: id, in: harness.workouts)!
        let third = harness.service.addExercise(
            to: workout, exercise: fly, recommendedSets: 3, recommendedReps: "12",
            configurationFields: [], recommendedConfigBySet: Array(repeating: [:], count: 3),
            userWorkouts: &harness.workouts, globalExercises: harness.globalExercises
        )!
        workout = harness.service.workout(id: id, in: harness.workouts)!

        #expect(
            !harness.service.moveExercise(
                in: workout,
                from: IndexSet(integer: 0),
                to: 0,
                userWorkouts: &harness.workouts,
                globalExercises: harness.globalExercises
            )
        )
        #expect(harness.service.workout(id: id, in: harness.workouts)?.exercises.map(\.id) == [first.id, second.id, third.id])
        #expect(
            !harness.service.moveExercise(
                in: workout,
                from: IndexSet(integer: 0),
                to: 1,
                userWorkouts: &harness.workouts,
                globalExercises: harness.globalExercises
            )
        )
        #expect(harness.service.workout(id: id, in: harness.workouts)?.exercises.map(\.id) == [first.id, second.id, third.id])

        #expect(
            harness.service.moveExercise(
                in: workout,
                from: IndexSet(integer: 0),
                to: 3,
                userWorkouts: &harness.workouts,
                globalExercises: harness.globalExercises
            )
        )
        #expect(harness.service.workout(id: id, in: harness.workouts)?.exercises.map(\.id) == [second.id, third.id, first.id])
        #expect(harness.store.loadWorkouts().first { $0.id == id }?.exercises.map(\.id) == [second.id, third.id, first.id])
    }

    @Test func deleteExercise_andUndoRoundTrip_restoresIndexAndSlotMapping() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let bench = harness.addStrengthExercise(name: "Undo Bench")
        let row = harness.addStrengthExercise(name: "Undo Row")
        let id = harness.createWorkout(name: "Undo Upper")
        var workout = harness.service.workout(id: id, in: harness.workouts)!
        let first = harness.service.addExercise(
            to: workout, exercise: bench, recommendedSets: 3, recommendedReps: "5",
            configurationFields: [], recommendedConfigBySet: Array(repeating: [:], count: 3),
            userWorkouts: &harness.workouts, globalExercises: harness.globalExercises
        )!
        workout = harness.service.workout(id: id, in: harness.workouts)!
        let second = harness.service.addExercise(
            to: workout, exercise: row, recommendedSets: 3, recommendedReps: "8",
            configurationFields: [], recommendedConfigBySet: Array(repeating: [:], count: 3),
            userWorkouts: &harness.workouts, globalExercises: harness.globalExercises
        )!
        workout = harness.service.workout(id: id, in: harness.workouts)!
        let slotId = workout.templateSlotId(forWorkoutExerciseRow: first.id)
        #expect(slotId != nil)

        let snapshot = harness.service.deleteExerciseReturningSnapshot(
            from: workout,
            exerciseId: first.id,
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )
        #expect(snapshot?.insertionIndex == 0)
        #expect(snapshot?.workoutExercise.id == first.id)
        #expect(snapshot?.templateSlotId == slotId)
        #expect(harness.service.workout(id: id, in: harness.workouts)?.exercises.map(\.id) == [second.id])

        harness.service.restoreWorkoutExercise(
            snapshot!,
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )
        workout = harness.service.workout(id: id, in: harness.workouts)!
        #expect(workout.exercises.map(\.id) == [first.id, second.id])
        #expect(workout.templateSlotId(forWorkoutExerciseRow: first.id) == slotId)

        harness.service.restoreWorkoutExercise(
            snapshot!,
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )
        #expect(harness.service.workout(id: id, in: harness.workouts)?.exercises.map(\.id) == [first.id, second.id])

        harness.service.deleteExercise(
            from: workout,
            exerciseId: second.id,
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )
        #expect(harness.service.workout(id: id, in: harness.workouts)?.exercises.map(\.id) == [first.id])
        #expect(harness.store.loadWorkouts().first { $0.id == id }?.exercises.map(\.id) == [first.id])

        #expect(
            harness.service.deleteExerciseReturningSnapshot(
                from: Workout(id: UUID(), name: "Missing", exercises: []),
                exerciseId: UUID(),
                userWorkouts: &harness.workouts,
                globalExercises: harness.globalExercises
            ) == nil
        )
    }

    // MARK: - Persistence

    @Test func saveWorkouts_persistsCleanlyAndLeavesReporterClear() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let bench = harness.addStrengthExercise(name: "Save Bench")
        let id = harness.createWorkout(name: "Save Day")
        let workout = harness.service.workout(id: id, in: harness.workouts)!
        _ = harness.service.addExercise(
            to: workout,
            exercise: bench,
            recommendedSets: 3,
            recommendedReps: "5",
            configurationFields: [],
            recommendedConfigBySet: Array(repeating: [:], count: 3),
            userWorkouts: &harness.workouts,
            globalExercises: harness.globalExercises
        )

        #expect(harness.service.saveWorkouts(&harness.workouts, globalExercises: harness.globalExercises))
        #expect(harness.reporter.alertMessage == nil)
        #expect(harness.store.loadWorkouts().map(\.id) == [id])
        #expect(harness.store.loadWorkouts().first?.exercises.count == 1)
        #expect(harness.store.loadWorkouts().first?.workoutKind == .strength)
    }

    // MARK: - Façade parity

    @Test func facade_createRenameMoveDeleteAndUniqueNames_matchServiceBehavior() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)

        let pushId = dm.createWorkout(name: "Push")
        let pullId = dm.createWorkout(name: "Pull")
        let cardioId = dm.createCardioWorkout(name: "Zone 2")
        #expect(dm.workout(id: pushId)?.name == "Push")
        #expect(dm.uniqueWorkoutName("Push") == "Push (2)")
        #expect(dm.uniqueWorkoutName("push") == "push")
        #expect(dm.uniqueWorkoutName("Push", excludingWorkoutId: pushId) == "Push")

        guard let push = dm.workout(id: pushId) else {
            Issue.record("Expected Push workout")
            return
        }
        dm.renameWorkout(push, newName: "  Push Day  ")
        dm.renameWorkout(push, newName: "   ")
        #expect(dm.workout(id: pushId)?.name == "Push Day")

        dm.moveWorkout(from: IndexSet(integer: 0), to: 3)
        #expect(dm.userWorkouts.map(\.id) == [pullId, cardioId, pushId])

        dm.setTrainingCycleWorkoutIds([pushId, pullId])
        dm.deleteWorkout(dm.workout(id: pullId)!)
        #expect(dm.userWorkouts.map(\.id) == [cardioId, pushId])
        #expect(dm.trainingProgram.cycleEntries == [.workout(pushId)])

        let reloaded = DataManager(modelContainer: container)
        #expect(reloaded.userWorkouts.map(\.id) == [cardioId, pushId])
        #expect(reloaded.workout(id: pushId)?.name == "Push Day")
        #expect(reloaded.trainingProgram.cycleEntries == [.workout(pushId)])
        #expect(reloaded.persistenceFailureReporter.alertMessage == nil)
    }

    @Test func facade_splitBuilderFlexibleSlotsAndExerciseCrud_persist() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let existingId = dm.createWorkout(name: "Existing")
        let bench = dm.addNewExercise(name: "Facade Bench", description: "", muscles: [.chest])
        let bike = dm.addNewCardioExercise(
            name: "Facade Bike",
            description: "",
            modality: .cardio,
            metadata: CardioExerciseMetadata(activityKind: .cycle, primaryMetric: .time, equipment: .bike)
        )
        let cycleBefore = dm.trainingProgram.cycleEntries

        dm.applySplitBuilderTemplates(
            workouts: [
                (
                    templateName: "Push",
                    exercises: [(exercise: bench, sets: 0, reps: "")]
                )
            ],
            sessionsPerWeek: 3,
            preferredWeekdays: [2, 4, 6],
            updateTrainingProgram: false
        )
        #expect(dm.trainingProgram.cycleEntries == cycleBefore)
        #expect(dm.userWorkouts.first?.name == "Push")
        #expect(dm.userWorkouts.last?.id == existingId)
        #expect(dm.userWorkouts.first?.exercises.first?.recommendedSets == 1)
        #expect(dm.userWorkouts.first?.exercises.first?.recommendedReps == "8-12")

        dm.applySplitBuilderTemplates(
            workouts: [
                (
                    templateName: "Pull",
                    exercises: [(exercise: bench, sets: 12, reps: "6")]
                )
            ],
            sessionsPerWeek: 4,
            preferredWeekdays: [1, 3, 5],
            updateTrainingProgram: true
        )
        let pullId = dm.userWorkouts.first!.id
        #expect(dm.userWorkouts.first?.name == "Pull")
        #expect(dm.userWorkouts.first?.exercises.first?.recommendedSets == 10)
        #expect(dm.trainingProgram.cycleEntries == [.workout(pullId)])
        #expect(dm.trainingProgram.sessionsPerWeek == 4)
        #expect(dm.trainingProgram.preferredWeekdays == [1, 3, 5])

        let slot = TemplateSlot(label: "Chest", targetedMuscles: [.chest], recommendedSets: 3, recommendedReps: "8")
        let appended = dm.appendFlexibleSlot(toWorkoutId: existingId, slot: slot)
        #expect(appended == slot.id)
        var updated = slot
        updated.label = "Upper Chest"
        dm.updateFlexibleSlot(workoutId: existingId, slot: updated)
        #expect(dm.flexibleSlots(from: dm.workout(id: existingId)!).first?.label == "Upper Chest")
        dm.removeFlexibleSlot(fromWorkoutId: existingId, slotId: slot.id)
        #expect(dm.flexibleSlots(from: dm.workout(id: existingId)!).isEmpty)

        let workout = dm.workout(id: existingId)!
        let strengthRow = dm.addExercise(
            to: workout,
            exercise: bench,
            recommendedSets: 3,
            recommendedReps: "5",
            configurationFields: [],
            recommendedConfigBySet: Array(repeating: [:], count: 3)
        )!
        let afterStrength = dm.workout(id: existingId)!
        let cardioRow = dm.addCardioExercise(
            to: afterStrength,
            exercise: bike,
            prescription: CardioPrescription(kind: .steadyState, targetDurationSec: 600)
        )!
        dm.updateCardioPrescription(
            workoutId: existingId,
            workoutExerciseId: cardioRow.id,
            prescription: CardioPrescription(kind: .custom)
        )
        #expect(dm.workout(id: existingId)?.exercises.last?.recommendedReps == "cardio")

        dm.moveExercise(in: dm.workout(id: existingId)!, from: IndexSet(integer: 0), to: 2)
        #expect(dm.workout(id: existingId)?.exercises.map(\.id) == [cardioRow.id, strengthRow.id])

        let snapshot = dm.deleteExerciseReturningSnapshot(from: dm.workout(id: existingId)!, exerciseId: cardioRow.id)
        #expect(snapshot?.workoutExercise.id == cardioRow.id)
        dm.restoreWorkoutExercise(snapshot!)
        #expect(dm.workout(id: existingId)?.exercises.map(\.id) == [cardioRow.id, strengthRow.id])
        dm.deleteExercise(from: dm.workout(id: existingId)!, exerciseId: strengthRow.id)
        #expect(dm.workout(id: existingId)?.exercises.map(\.id) == [cardioRow.id])

        dm.refreshWorkoutKind(workoutId: existingId)
        #expect(dm.workout(id: existingId)?.workoutKind == .cardio)
        dm.setWorkoutKind(dm.workout(id: existingId)!, kind: .hybrid)
        #expect(dm.workout(id: existingId)?.workoutKind == .cardio)

        #expect(dm.saveWorkouts())
        #expect(dm.persistenceFailureReporter.alertMessage == nil)

        let reloaded = DataManager(modelContainer: container)
        #expect(reloaded.workout(id: pullId)?.exercises.first?.recommendedSets == 10)
        #expect(reloaded.workout(id: existingId)?.exercises.map(\.id) == [cardioRow.id])
        #expect(reloaded.trainingProgram.cycleEntries == [.workout(pullId)])
        #expect(reloaded.persistenceFailureReporter.alertMessage == nil)
    }
}

@MainActor
private final class Harness {
    let container: ModelContainer
    let store: WorkoutStore
    let reporter: PersistenceFailureReporter
    let service: WorkoutLibraryService
    var workouts: [Workout] = []
    var globalExercises: [Exercise] = []
    var program: TrainingProgramState
    var sessions: [WorkoutSession] = []

    static func make() throws -> Harness {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let store = WorkoutStore(modelContext: ModelContext(container))
        let reporter = PersistenceFailureReporter()
        let service = WorkoutLibraryService(store: store, failureReporter: reporter)
        return Harness(
            container: container,
            store: store,
            reporter: reporter,
            service: service,
            program: TrainingProgramState.empty(anchorDayKey: TrainingProgramState.dayKey(for: Date()))
        )
    }

    init(
        container: ModelContainer,
        store: WorkoutStore,
        reporter: PersistenceFailureReporter,
        service: WorkoutLibraryService,
        program: TrainingProgramState
    ) {
        self.container = container
        self.store = store
        self.reporter = reporter
        self.service = service
        self.program = program
    }

    func cleanup() {}

    @discardableResult
    func createWorkout(name: String) -> UUID {
        service.createWorkout(
            name: name,
            userWorkouts: &workouts,
            globalExercises: globalExercises
        )
    }

    @discardableResult
    func addStrengthExercise(name: String) -> Exercise {
        let exercise = Exercise(
            id: UUID(),
            name: name,
            description: "",
            targetedMuscles: [.chest],
            isCustom: true
        )
        globalExercises.append(exercise)
        return exercise
    }

    @discardableResult
    func addCardioExercise(name: String) -> Exercise {
        let exercise = Exercise(
            id: UUID(),
            name: name,
            description: "",
            targetedMuscles: [.other],
            isCustom: true,
            modality: .cardio,
            cardioMetadata: CardioExerciseMetadata(activityKind: .cycle, primaryMetric: .time, equipment: .bike)
        )
        globalExercises.append(exercise)
        return exercise
    }
}

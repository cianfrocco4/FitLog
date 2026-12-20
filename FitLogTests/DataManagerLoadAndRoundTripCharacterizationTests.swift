//
//  DataManagerLoadAndRoundTripCharacterizationTests.swift
//  FitLogTests
//
//  Pins DataManager loadAll / cold-start behavior and save-reload round trips.
//  Characterization: these tests record what the code does today, including quirks.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite(.serialized)
@MainActor
struct DataManagerLoadAndRoundTripCharacterizationTests {

    // MARK: - A. loadAll / cold start and reload

    @Test func coldStart_emptyStore_seedsExerciseLibraryAndEmptyUserData() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)

        #expect(!dm.globalExercises.isEmpty)
        #expect(dm.userWorkouts.isEmpty)
        #expect(dm.completedSessions.isEmpty)
        #expect(dm.dynamicProgramState == nil)
        #expect(dm.trainingProgram.cycleEntries.isEmpty)
        #expect(dm.trainingProgram.sessionsPerWeek == 3)
        #expect(dm.bodyMetricEntries.isEmpty)
        #expect(dm.progressPhotoRecords.isEmpty)
        #expect(dm.splitPresetStore.loadPresets().isEmpty)
        #expect(dm.prStore.loadAllForBackup().isEmpty)
    }

    @Test func reload_secondDataManagerOnSameContainer_seesPersistedState() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)

        let workoutId = dm.createWorkout(name: "Push A")
        let exercise = dm.addNewExercise(name: "Char Bench", description: "press", muscles: [.chest])
        dm.setLocalExerciseDisplayName(for: exercise.id, customName: "My Bench")
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        dm.appendCompletedSession(
            DataManagerTestSupport.completedSession(
                workout: Workout(id: workoutId, name: "Push A", exercises: []),
                startTime: start
            )
        )
        dm.setTrainingCycleWorkoutIds([workoutId])
        dm.setTrainingSessionsPerWeek(4)
        #expect(dm.saveSplitPreset(
            name: "Reload Split",
            days: DataManagerTestSupport.sampleSplitDays(),
            sessionsPerWeek: 3,
            preferredWeekdays: [2, 4]
        ))
        dm.upsertBodyMetric(BodyMetricEntry(id: UUID(), date: start, bodyWeightLb: 181))

        let reloaded = DataManager(modelContainer: container)

        #expect(reloaded.userWorkouts.map(\.id) == [workoutId])
        #expect(reloaded.userWorkouts.first?.name == "Push A")
        #expect(reloaded.globalExercises.contains(where: { $0.id == exercise.id && $0.name == "Char Bench" }))
        #expect(reloaded.hasLocalDisplayName(for: exercise.id))
        #expect(reloaded.resolvedDisplayName(for: exercise) == "My Bench")
        #expect(reloaded.completedSessions.count == 1)
        #expect(reloaded.completedSessions.first?.workout.id == workoutId)
        #expect(reloaded.trainingProgram.cycleEntries == [.workout(workoutId)])
        #expect(reloaded.trainingProgram.sessionsPerWeek == 4)
        #expect(reloaded.splitPresetStore.loadPresets().contains(where: { $0.name == "Reload Split" }))
        #expect(reloaded.bodyMetricEntries.contains(where: { $0.bodyWeightLb == 181 }))
        #expect(Set(reloaded.globalExercises.map(\.id)) == Set(dm.globalExercises.map(\.id)))
    }

    @Test func coldReopen_diskBackedStore_persistsAcrossContainerRecreation() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "FitLogDMChar_\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let storeURL = directory.appending(path: "FitLogData.store")
        defer { DataManagerTestSupport.removeItem(at: directory) }

        let workoutId: UUID
        let exerciseId: UUID
        do {
            let container = try DataManagerTestSupport.openDiskContainer(storeURL: storeURL)
            let dm = DataManager(modelContainer: container)
            workoutId = dm.createWorkout(name: "Disk Push")
            exerciseId = dm.addNewExercise(name: "Disk Curl", description: "", muscles: [.biceps]).id
            dm.setTrainingCycleWorkoutIds([workoutId])
        }

        let reopened = try DataManagerTestSupport.openDiskContainer(storeURL: storeURL)
        let dm2 = DataManager(modelContainer: reopened)

        #expect(dm2.userWorkouts.map(\.id) == [workoutId])
        #expect(dm2.userWorkouts.first?.name == "Disk Push")
        #expect(dm2.globalExercises.contains(where: { $0.id == exerciseId }))
        #expect(dm2.trainingProgram.cycleEntries == [.workout(workoutId)])
        #expect(!dm2.globalExercises.isEmpty)
    }

    @Test func loadAll_calledTwice_isIdempotent() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let workoutId = dm.createWorkout(name: "Idempotent")
        let exerciseIds = dm.globalExercises.map(\.id)
        let sessionCount = dm.completedSessions.count

        dm.loadAll()

        // ExerciseStore.loadExercises() has no sort descriptor, so compare identity sets.
        #expect(Set(dm.globalExercises.map(\.id)) == Set(exerciseIds))
        #expect(dm.globalExercises.count == exerciseIds.count)
        #expect(dm.userWorkouts.map(\.id) == [workoutId])
        #expect(dm.completedSessions.count == sessionCount)
        #expect(Set(dm.globalExercises.map(\.id)).count == dm.globalExercises.count)
    }

    @Test func seededLibrary_notDuplicatedAcrossReload() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let firstIds = dm.globalExercises.map(\.id)
        let firstCount = dm.globalExercises.count
        #expect(firstCount > 0)
        #expect(Set(firstIds).count == firstCount)

        let reloaded = DataManager(modelContainer: container)
        #expect(reloaded.globalExercises.count == firstCount)
        #expect(Set(reloaded.globalExercises.map(\.id)) == Set(firstIds))
        #expect(Set(reloaded.globalExercises.map(\.id)).count == reloaded.globalExercises.count)
    }

    // MARK: - B. Save and reload round trips

    @Test func workouts_createRenameReorder_persistAcrossReload() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)

        let pushId = dm.createWorkout(name: "Push")
        let pullId = dm.createWorkout(name: "Pull")
        let cardioId = dm.createCardioWorkout(name: "Zone 2")
        guard let push = dm.workout(id: pushId) else {
            Issue.record("Expected Push workout")
            return
        }
        dm.renameWorkout(push, newName: "  Push Day  ")
        dm.moveWorkout(from: IndexSet(integer: 0), to: 3)

        let namesAfterMove = dm.userWorkouts.map(\.name)
        let idsAfterMove = dm.userWorkouts.map(\.id)
        let kindsAfterMove = dm.userWorkouts.map(\.workoutKind)

        let reloaded = DataManager(modelContainer: container)
        #expect(reloaded.userWorkouts.map(\.id) == idsAfterMove)
        #expect(reloaded.userWorkouts.map(\.name) == namesAfterMove)
        #expect(reloaded.userWorkouts.map(\.workoutKind) == kindsAfterMove)
        #expect(reloaded.workout(id: pushId)?.name == "Push Day")
        #expect(reloaded.workout(id: pullId)?.name == "Pull")
        #expect(reloaded.workout(id: cardioId) != nil)
        // Empty cardio workouts currently re-derive to `.strength` inside `saveWorkouts()`.
        #expect(reloaded.workout(id: cardioId)?.workoutKind == dm.workout(id: cardioId)?.workoutKind)
    }

    @Test func workoutExercises_addMoveUpdate_persistOrder() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)

        let bench = dm.addNewExercise(name: "Char Bench Press", description: "", muscles: [.chest])
        let row = dm.addNewExercise(name: "Char Row", description: "", muscles: [.lats])
        let workoutId = dm.createWorkout(name: "Upper")
        guard var workout = dm.workout(id: workoutId) else {
            Issue.record("Expected Upper workout")
            return
        }

        let first = dm.addExercise(
            to: workout,
            exercise: bench,
            recommendedSets: 3,
            recommendedReps: "5",
            configurationFields: [],
            recommendedConfigBySet: Array(repeating: [:], count: 3)
        )
        workout = dm.workout(id: workoutId)!
        let second = dm.addExercise(
            to: workout,
            exercise: row,
            recommendedSets: 3,
            recommendedReps: "8",
            configurationFields: [],
            recommendedConfigBySet: Array(repeating: [:], count: 3)
        )
        #expect(first != nil)
        #expect(second != nil)

        workout = dm.workout(id: workoutId)!
        dm.moveExercise(in: workout, from: IndexSet(integer: 0), to: 2)

        var renamed = bench
        renamed.name = "Char Bench Updated"
        dm.updateExercise(renamed)

        let order = dm.workout(id: workoutId)?.exercises.map(\.id) ?? []
        #expect(order == [second!.id, first!.id])

        let reloaded = DataManager(modelContainer: container)
        let persisted = reloaded.workout(id: workoutId)
        #expect(persisted?.exercises.map(\.id) == order)
        #expect(reloaded.globalExercises.first(where: { $0.id == bench.id })?.name == "Char Bench Updated")
        if case .flexible(let blueprint) = persisted?.exercises.last?.resolution {
            #expect(blueprint.defaultExerciseId == bench.id)
            #expect(blueprint.targetedMuscles == [.chest])
        } else {
            Issue.record("Expected flexible slot after addExercise")
        }
    }

    @Test func flexibleSlots_appendUpdateRemove_persist() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)

        let slotA = TemplateSlot(label: "Chest", targetedMuscles: [.chest], recommendedSets: 3, recommendedReps: "8")
        let slotB = TemplateSlot(label: "Back", targetedMuscles: [.lats], recommendedSets: 4, recommendedReps: "10")
        let workoutId = dm.createWorkoutWithFlexibleSlots(name: "Flex Day", slots: [slotA])

        let appendedId = dm.appendFlexibleSlot(toWorkoutId: workoutId, slot: slotB)
        #expect(appendedId == slotB.id)

        var updated = slotA
        updated.label = "Upper Chest"
        updated.recommendedSets = 5
        dm.updateFlexibleSlot(workoutId: workoutId, slot: updated)

        let reloaded = DataManager(modelContainer: container)
        let workout = reloaded.workout(id: workoutId)
        #expect(workout?.name == "Flex Day")
        let slots = reloaded.flexibleSlots(from: workout!)
        #expect(slots.map(\.id) == [slotA.id, slotB.id])
        #expect(slots.first?.label == "Upper Chest")
        #expect(slots.first?.recommendedSets == 5)

        reloaded.removeFlexibleSlot(fromWorkoutId: workoutId, slotId: slotB.id)
        let afterRemove = DataManager(modelContainer: container)
        let remaining = afterRemove.flexibleSlots(from: afterRemove.workout(id: workoutId)!)
        #expect(remaining.map(\.id) == [slotA.id])
    }

    @Test func exercises_customAddAndUpdate_persist() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)

        let strength = dm.addNewExercise(name: "Char Custom Lift", description: "custom", muscles: [.quads])
        let cardio = dm.addNewCardioExercise(
            name: "Char Custom Bike",
            description: "zone 2",
            modality: .cardio,
            metadata: CardioExerciseMetadata(activityKind: .cycle, primaryMetric: .time, equipment: .bike)
        )
        #expect(strength.isCustom)
        #expect(cardio.isCustom)
        #expect(cardio.modality == .cardio)

        var edited = strength
        edited.description = "updated custom"
        dm.updateExercise(edited)

        let reloaded = DataManager(modelContainer: container)
        #expect(reloaded.globalExercises.first(where: { $0.id == strength.id })?.description == "updated custom")
        #expect(reloaded.globalExercises.first(where: { $0.id == cardio.id })?.name == "Char Custom Bike")
        #expect(reloaded.globalExercises.first(where: { $0.id == cardio.id })?.modality == .cardio)
    }

    @Test func displayNames_setAndClear_persist() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let exercise = dm.addNewExercise(name: "Char Display Lift", description: "", muscles: [.chest])

        dm.setLocalExerciseDisplayName(for: exercise.id, customName: "  Arena Bench  ")
        #expect(dm.hasLocalDisplayName(for: exercise.id))
        #expect(dm.resolvedDisplayName(for: exercise) == "Arena Bench")

        let reloaded = DataManager(modelContainer: container)
        let reloadedExercise = reloaded.globalExercises.first(where: { $0.id == exercise.id })!
        #expect(reloaded.hasLocalDisplayName(for: exercise.id))
        #expect(reloaded.resolvedDisplayName(for: reloadedExercise) == "Arena Bench")

        reloaded.clearLocalExerciseDisplayName(for: exercise.id)
        #expect(!reloaded.hasLocalDisplayName(for: exercise.id))

        let afterClear = DataManager(modelContainer: container)
        #expect(!afterClear.hasLocalDisplayName(for: exercise.id))
        #expect(afterClear.resolvedDisplayName(for: reloadedExercise) == "Char Display Lift")
    }

    @Test func sessions_appendCompleted_persistAndSortByStartTime() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let workout = Workout(id: UUID(), name: "History", exercises: [])

        let later = DataManagerTestSupport.completedSession(
            workout: workout,
            startTime: Date(timeIntervalSince1970: 1_800_000_200)
        )
        let earlier = DataManagerTestSupport.completedSession(
            workout: workout,
            startTime: Date(timeIntervalSince1970: 1_800_000_100)
        )
        dm.appendCompletedSession(later)
        dm.appendCompletedSession(earlier)

        var upserted = earlier
        upserted.sessionNotes = "updated notes"
        dm.appendCompletedSession(upserted)

        let reloaded = DataManager(modelContainer: container)
        #expect(reloaded.completedSessions.count == 2)
        #expect(reloaded.completedSessions.map(\.id) == [earlier.id, later.id])
        #expect(reloaded.completedSessions.first?.sessionNotes == "updated notes")
        #expect(DataManagerTestSupport.datesMatch(
            reloaded.completedSessions[0].startTime,
            earlier.startTime
        ))
        #expect(DataManagerTestSupport.datesMatch(
            reloaded.completedSessions[1].startTime,
            later.startTime
        ))
    }

    @Test func sessions_appendInProgressSession_notReturnedAsCompleted() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let workout = Workout(id: UUID(), name: "Live", exercises: [])
        let live = DataManagerTestSupport.inProgressSession(
            workout: workout,
            startTime: Date(timeIntervalSince1970: 1_800_000_300)
        )

        dm.appendCompletedSession(live)
        // In-memory list currently keeps the in-progress row until the next load.
        #expect(dm.completedSessions.contains(where: { $0.id == live.id }))
        #expect(dm.sessionStore.loadActiveSession()?.id == live.id)
        #expect(dm.sessionStore.loadSessions().contains(where: { $0.id == live.id }) == false)

        let reloaded = DataManager(modelContainer: container)
        #expect(reloaded.completedSessions.contains(where: { $0.id == live.id }) == false)
        #expect(reloaded.sessionStore.loadActiveSession()?.id == live.id)
    }

    @Test func trainingProgram_cycleAndOverrides_persist() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let workoutId = dm.createWorkout(name: "Cycle Day")
        let dayKey = "2026-12-21"

        dm.setTrainingCycleWorkoutIds([workoutId])
        dm.setTrainingSessionsPerWeek(5)
        dm.setTrainingDayOverride(dayKey: dayKey, intent: .rest)

        let reloaded = DataManager(modelContainer: container)
        #expect(reloaded.trainingProgram.cycleEntries == [.workout(workoutId)])
        #expect(reloaded.trainingProgram.sessionsPerWeek == 5)
        #expect(reloaded.trainingProgram.dayOverrides[dayKey]?.intent == .rest)
    }

    @Test func dynamicProgram_setAndClear_persistAndSyncTrainingProgram() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let state = DataManagerTestSupport.sampleDynamicProgramState(sessionsPerWeek: 4)

        dm.setDynamicProgramState(state)
        #expect(dm.dynamicProgramState?.program.id == state.program.id)
        #expect(dm.trainingProgram.sessionsPerWeek == 4)
        #expect(dm.trainingProgram.preferredWeekdays == [2, 4, 6])

        let reloaded = DataManager(modelContainer: container)
        #expect(reloaded.dynamicProgramState?.program.id == state.program.id)
        #expect(reloaded.dynamicProgramState?.program.name == "Characterization Block")
        #expect(reloaded.trainingProgram.sessionsPerWeek == 4)
        #expect(reloaded.dynamicProgramStore.loadActiveState()?.program.id == state.program.id)

        reloaded.setDynamicProgramState(nil)
        #expect(reloaded.dynamicProgramState == nil)

        let afterClear = DataManager(modelContainer: container)
        #expect(afterClear.dynamicProgramState == nil)
        #expect(afterClear.dynamicProgramStore.loadActiveState() == nil)
    }

    @Test func splitPresets_saveSplitPreset_persistAndVisibleToStore() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let days = DataManagerTestSupport.sampleSplitDays()

        #expect(dm.saveSplitPreset(name: "   ", days: days, sessionsPerWeek: 3, preferredWeekdays: [2]) == false)
        #expect(dm.saveSplitPreset(name: "Empty Days", days: [], sessionsPerWeek: 3, preferredWeekdays: [2]) == false)
        #expect(dm.saveSplitPreset(
            name: "  Push Pull  ",
            days: days,
            sessionsPerWeek: 99,
            preferredWeekdays: [0, 2, 9, 5]
        ))

        let stored = dm.splitPresetStore.loadPresets()
        #expect(stored.count == 1)
        #expect(stored.first?.name == "Push Pull")
        #expect(stored.first?.sessionsPerWeek == 7)
        let weekdays = (try? JSONDecoder().decode([Int].self, from: stored.first?.preferredWeekdaysData ?? Data())) ?? []
        #expect(weekdays == [2, 5])

        let reloaded = DataManager(modelContainer: container)
        let reloadedPresets = reloaded.splitPresetStore.loadPresets()
        #expect(reloadedPresets.count == 1)
        #expect(reloadedPresets.first?.name == "Push Pull")
        #expect(reloadedPresets.first?.days.count == 1)
    }

    @Test func bodyMetrics_upsertDelete_persist() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        defer { DataManagerTestSupport.resetSharedBodyMetricsDisk() }

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let older = BodyMetricEntry(
            id: UUID(),
            date: Date(timeIntervalSince1970: 1_800_000_000),
            bodyWeightLb: 180
        )
        let newer = BodyMetricEntry(
            id: UUID(),
            date: Date(timeIntervalSince1970: 1_800_100_000),
            bodyWeightLb: 179
        )
        dm.upsertBodyMetric(older)
        dm.upsertBodyMetric(newer)
        #expect(dm.bodyMetricEntries.map(\.id) == [newer.id, older.id])

        var updated = newer
        updated.bodyWeightLb = 178
        dm.upsertBodyMetric(updated)
        #expect(dm.bodyMetricEntries.first?.bodyWeightLb == 178)
        #expect(dm.bodyMetricEntries.count == 2)

        let reloaded = DataManager(modelContainer: container)
        #expect(reloaded.bodyMetricEntries.map(\.id) == [newer.id, older.id])
        #expect(reloaded.bodyMetricEntries.first?.bodyWeightLb == 178)

        reloaded.deleteBodyMetric(id: newer.id)
        let afterDelete = DataManager(modelContainer: container)
        #expect(afterDelete.bodyMetricEntries.map(\.id) == [older.id])
    }
}

//
//  RoutineSharingImportCoordinator.swift
//  FitLog
//
//  Holds pre-commit import state. Persistence happens only after Confirm.
//

import Foundation
import Observation

@Observable
@MainActor
final class RoutineSharingImportCoordinator {
    var preview: RoutineSharingPreview?
    var errorMessage: String?
    var mappingOverrides: [CSVExerciseMappingOverride] = []
    var collisionResolution: RoutineSharingCollisionResolution?
    var programImportMode: RoutineSharingProgramImportMode?
    var source: RoutineSharingImportSource = .jsonFile

    private var remapStore: any CSVExerciseRemapStoring
    private var sidecarStore: any RoutineSupersetSidecarStoring

    init(
        remapStore: any CSVExerciseRemapStoring = UserDefaultsCSVExerciseRemapStore(),
        sidecarStore: any RoutineSupersetSidecarStoring = UserDefaultsRoutineSupersetSidecarStore()
    ) {
        self.remapStore = remapStore
        self.sidecarStore = sidecarStore
    }

    var canConfirm: Bool {
        preview != nil && errorMessage == nil
    }

    func reset() {
        preview = nil
        errorMessage = nil
        mappingOverrides = []
        collisionResolution = nil
        programImportMode = nil
    }

    func loadJSON(
        _ data: Data,
        library: [Exercise],
        limitations: [TrainingLimitation],
        existingWorkoutNames: [String],
        existingProgramName: String?
    ) {
        source = .jsonFile
        load {
            try RoutineSharingImportService.preview(
                json: data,
                library: library,
                remapStore: remapStore,
                mappingOverrides: mappingOverrides,
                limitations: limitations,
                existingWorkoutNames: existingWorkoutNames,
                existingProgramName: existingProgramName
            )
        }
    }

    func loadShareURL(
        _ url: URL,
        library: [Exercise],
        limitations: [TrainingLimitation],
        existingWorkoutNames: [String],
        existingProgramName: String?
    ) {
        source = .shareLink
        load {
            try RoutineSharingImportService.preview(
                shareURL: url,
                library: library,
                remapStore: remapStore,
                mappingOverrides: mappingOverrides,
                limitations: limitations,
                existingWorkoutNames: existingWorkoutNames,
                existingProgramName: existingProgramName
            )
        }
    }

    func loadPastedText(
        _ text: String,
        library: [Exercise],
        limitations: [TrainingLimitation],
        existingWorkoutNames: [String],
        existingProgramName: String?
    ) {
        source = .pastedLink
        load {
            let document = try RoutineShareLinkCodec.document(fromPastedText: text)
            return RoutineSharingImportService.preview(
                document: document,
                library: library,
                remapStore: remapStore,
                mappingOverrides: mappingOverrides,
                limitations: limitations,
                existingWorkoutNames: existingWorkoutNames,
                existingProgramName: existingProgramName
            )
        }
    }

    func refreshPreview(
        library: [Exercise],
        limitations: [TrainingLimitation],
        existingWorkoutNames: [String],
        existingProgramName: String?
    ) {
        guard let document = preview?.document else { return }
        preview = RoutineSharingImportService.preview(
            document: document,
            library: library,
            remapStore: remapStore,
            mappingOverrides: mappingOverrides,
            limitations: limitations,
            existingWorkoutNames: existingWorkoutNames,
            existingProgramName: existingProgramName
        )
        errorMessage = nil
    }

    func acceptSuggestion(_ row: CSVExerciseMappingRow) {
        guard let id = row.suggestedExerciseID, let name = row.suggestedExerciseName else { return }
        upsertOverride(
            CSVExerciseMappingOverride(
                importedName: row.importedName,
                decision: .link(exerciseID: id, displayName: name)
            )
        )
    }

    func remap(_ row: CSVExerciseMappingRow, to exercise: Exercise) {
        upsertOverride(
            CSVExerciseMappingOverride(
                importedName: row.importedName,
                decision: .link(exerciseID: exercise.id, displayName: exercise.name)
            )
        )
    }

    func createCustom(_ row: CSVExerciseMappingRow, name: String) {
        upsertOverride(
            CSVExerciseMappingOverride(
                importedName: row.importedName,
                decision: .createCustom(displayName: name)
            )
        )
    }

    func confirmCreateAsNew() {
        collisionResolution = .createAsNew
    }

    func chooseProgramImportMode(_ mode: RoutineSharingProgramImportMode) {
        programImportMode = mode
    }

    /// Builds a commit plan. Does not persist workouts, programs, or mapping memory.
    func makeCommitPlan(
        library: [Exercise],
        existingWorkoutNames: [String]
    ) throws -> RoutineSharingCommitPlan {
        guard let preview else { throw RoutineSharingError.nothingToImport }
        return try RoutineSharingCommitPlanner.plan(
            preview: preview,
            library: library,
            existingWorkoutNames: existingWorkoutNames,
            collisionResolution: collisionResolution,
            programImportMode: programImportMode
        )
    }

    /// Persist mapping memory and supersets after the caller has saved the new library rows.
    func persistConfirmedSideEffects(plan: RoutineSharingCommitPlan, library: [Exercise]) {
        CSVExerciseMappingService.persistConfirmedMappings(
            from: plan.mappingRows,
            store: remapStore,
            library: library
        )
        for (workoutID, assignments) in plan.supersetsByWorkoutID {
            sidecarStore.save(assignments, forWorkoutID: workoutID)
        }
    }

    private func upsertOverride(_ override: CSVExerciseMappingOverride) {
        mappingOverrides.removeAll {
            ExerciseNameResolution.normalizationKey($0.importedName)
                == ExerciseNameResolution.normalizationKey(override.importedName)
        }
        mappingOverrides.append(override)
    }

    private func load(_ work: () throws -> RoutineSharingPreview) {
        mappingOverrides = []
        collisionResolution = nil
        programImportMode = nil
        do {
            preview = try work()
            errorMessage = nil
        } catch let error as RoutineSharingError {
            preview = nil
            errorMessage = error.errorDescription
        } catch {
            preview = nil
            errorMessage = RoutineSharingError.malformedJSON.errorDescription
        }
    }
}

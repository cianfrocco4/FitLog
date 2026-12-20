//
//  ExerciseLibraryService.swift
//  FitLog
//
//  Global exercise CRUD, local display-name overrides, and default library seeding.
//  Callers own the in-memory exercise and display-name collections.
//

import Foundation

@MainActor
final class ExerciseLibraryService {
    private let store: ExerciseStore
    private let failureReporter: PersistenceFailureReporter
    private let userDefaults: UserDefaults

    init(
        store: ExerciseStore,
        failureReporter: PersistenceFailureReporter,
        userDefaults: UserDefaults = .standard
    ) {
        self.store = store
        self.failureReporter = failureReporter
        self.userDefaults = userDefaults
    }

    // MARK: - Load / save

    func loadExercises() -> [Exercise] {
        store.loadExercises()
    }

    func loadDisplayNames() -> [UUID: String] {
        store.loadDisplayNames()
    }

    @discardableResult
    func saveExercises(_ exercises: [Exercise]) -> Bool {
        let ok = store.saveExercises(exercises)
        if !ok {
            failureReporter.report("Could not save exercises. Your last change may not persist after you quit the app.")
        }
        return ok
    }

    func saveDisplayNames(_ names: [UUID: String]) {
        store.saveDisplayNames(names)
    }

    // MARK: - Global exercises

    @discardableResult
    func addNewExercise(
        name: String,
        description: String,
        muscles: [MuscleGroup],
        into exercises: inout [Exercise]
    ) -> Exercise {
        let new = Exercise(id: UUID(), name: name, description: description, targetedMuscles: muscles, isCustom: true, configurationOptions: [])
        exercises.append(new)
        saveExercises(exercises)
        return new
    }

    @discardableResult
    func addNewCardioExercise(
        name: String,
        description: String,
        modality: ExerciseModality,
        metadata: CardioExerciseMetadata,
        into exercises: inout [Exercise]
    ) -> Exercise {
        let resolvedModality: ExerciseModality = modality == .strength ? .cardio : modality
        let new = Exercise(
            id: UUID(),
            name: name,
            description: description,
            targetedMuscles: [.other],
            isCustom: true,
            configurationOptions: [],
            modality: resolvedModality,
            cardioMetadata: metadata
        )
        exercises.append(new)
        saveExercises(exercises)
        return new
    }

    /// Replaces the matching library row. Returns `false` when `exercise.id` is unknown.
    @discardableResult
    func updateExercise(_ exercise: Exercise, in exercises: inout [Exercise]) -> Bool {
        guard let idx = exercises.firstIndex(where: { $0.id == exercise.id }) else { return false }
        exercises[idx] = exercise
        return true
    }

    func removeGlobalExercise(_ exercise: Exercise, from exercises: inout [Exercise]) {
        exercises.removeAll { $0.id == exercise.id }
    }

    // MARK: - Local exercise display names

    func resolvedDisplayName(
        for exercise: Exercise,
        globalExercises: [Exercise],
        localNames: [UUID: String]
    ) -> String {
        store.resolvedDisplayName(for: exercise, globalExercises: globalExercises, localNames: localNames)
    }

    func displayName(
        for snapshot: ExerciseSnapshot,
        globalExercises: [Exercise],
        localNames: [UUID: String]
    ) -> String {
        store.displayName(for: snapshot, globalExercises: globalExercises, localNames: localNames)
    }

    func resolveExercise(for snapshot: ExerciseSnapshot, in globalExercises: [Exercise]) -> Exercise? {
        globalExercises.first { $0.id == snapshot.exerciseId }
    }

    func displayName(
        for we: WorkoutExercise,
        globalExercises: [Exercise],
        localNames: [UUID: String]
    ) -> String {
        store.displayName(for: we, globalExercises: globalExercises, localNames: localNames)
    }

    func hasLocalDisplayName(for exerciseId: UUID, in localNames: [UUID: String]) -> Bool {
        guard let s = localNames[exerciseId] else { return false }
        return !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func setLocalExerciseDisplayName(
        for exerciseId: UUID,
        customName: String?,
        globalExercises: [Exercise],
        localNames: inout [UUID: String]
    ) {
        guard let ex = globalExercises.first(where: { $0.id == exerciseId }) else { return }
        let trimmed = customName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var next = localNames
        if trimmed.isEmpty || trimmed.caseInsensitiveCompare(ex.name) == .orderedSame {
            next.removeValue(forKey: exerciseId)
        } else {
            next[exerciseId] = trimmed
        }
        localNames = next
        saveDisplayNames(localNames)
    }

    func clearLocalExerciseDisplayName(for exerciseId: UUID, localNames: inout [UUID: String]) {
        var next = localNames
        next.removeValue(forKey: exerciseId)
        localNames = next
        saveDisplayNames(localNames)
    }

    // MARK: - Exercise library seeding

    private static var defaultExerciseNames: Set<String> {
        StrengthExerciseSeed.builtInNames
    }

    func migrateLegacyCustomExercises(in exercises: inout [Exercise]) {
        let builtInNames = Self.defaultExerciseNames.union(CardioExerciseSeed.builtInNames)
        var changed = false
        for i in exercises.indices {
            if !exercises[i].isCustom && !builtInNames.contains(exercises[i].name) {
                exercises[i].isCustom = true
                changed = true
            }
        }
        if changed { saveExercises(exercises) }
    }

    /// One-time backfill of default setup options (grip, attachment, foot position) onto
    /// bundled machines. Only fills empty option lists, so user edits survive.
    func seedExerciseSetupOptionsIfNeeded(in exercises: inout [Exercise]) {
        let key = ExerciseSetupOptionSeed.completedUserDefaultsKey
        guard !userDefaults.bool(forKey: key) else { return }
        if ExerciseSetupOptionSeed.merge(into: &exercises) {
            saveExercises(exercises)
        }
        userDefaults.set(true, forKey: key)
    }

    /// Idempotent merge of bundled cardio catalog by stable seed UUIDs.
    func preloadCardioExerciseLibraryIfNeeded(in exercises: inout [Exercise]) {
        let key = CardioExerciseSeed.completedUserDefaultsKey
        let alreadyDone = userDefaults.bool(forKey: key)
        let added = CardioExerciseSeed.merge(into: &exercises)
        if added {
            saveExercises(exercises)
        }
        if added || !alreadyDone {
            userDefaults.set(true, forKey: key)
        }
    }

    func preloadFullExerciseLibrary(into exercises: inout [Exercise]) {
        exercises = StrengthExerciseSeed.allExercises()
        ExerciseSetupOptionSeed.merge(into: &exercises)
        saveExercises(exercises)
    }

    /// Adds newly bundled strength rows for existing libraries without touching custom exercises.
    func mergeBuiltInStrengthExerciseLibraryIfNeeded(in exercises: inout [Exercise]) {
        guard StrengthExerciseSeed.merge(into: &exercises) else { return }
        ExerciseSetupOptionSeed.merge(into: &exercises)
        saveExercises(exercises)
    }

    func backfillStrengthExerciseMetadataIfNeeded(in exercises: inout [Exercise]) {
        let key = "fitlog.strengthExerciseMetadataV1"
        guard !userDefaults.bool(forKey: key) else { return }
        var changed = false
        for index in exercises.indices {
            guard exercises[index].modality == .strength, !exercises[index].isCustom else { continue }
            let beforeRole = exercises[index].exerciseRole
            let beforePattern = exercises[index].movementPattern
            StrengthExerciseMetadataCatalog.apply(to: &exercises[index])
            if exercises[index].exerciseRole != beforeRole
                || exercises[index].movementPattern != beforePattern {
                changed = true
            }
        }
        if changed { saveExercises(exercises) }
        userDefaults.set(true, forKey: key)
    }
}

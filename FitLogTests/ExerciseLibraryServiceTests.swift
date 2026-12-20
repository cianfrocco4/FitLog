//
//  ExerciseLibraryServiceTests.swift
//  FitLogTests
//
//  Direct coverage for the extracted exercise-library service, plus façade
//  parity checks that DataManager forwarding stays behavior-identical.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite(.serialized)
@MainActor
struct ExerciseLibraryServiceTests {

    // MARK: - Global exercises

    @Test func addNewExercise_appendsCustomStrengthRowAndPersists() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        var exercises: [Exercise] = []

        let created = harness.service.addNewExercise(
            name: "Garage Pin Press",
            description: "custom",
            muscles: [.chest],
            into: &exercises
        )

        #expect(created.isCustom)
        #expect(created.modality == .strength)
        #expect(created.name == "Garage Pin Press")
        #expect(exercises.map(\.id) == [created.id])
        #expect(harness.store.loadExercises().map(\.id) == [created.id])
        #expect(harness.reporter.alertMessage == nil)
    }

    @Test func addNewExercise_allowsDuplicateNames() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        var exercises: [Exercise] = []

        let first = harness.service.addNewExercise(
            name: "Same Name Lift",
            description: "",
            muscles: [.lats],
            into: &exercises
        )
        let second = harness.service.addNewExercise(
            name: "Same Name Lift",
            description: "",
            muscles: [.lats],
            into: &exercises
        )

        #expect(first.id != second.id)
        #expect(exercises.count == 2)
        #expect(Set(exercises.map(\.name)) == ["Same Name Lift"])
        #expect(harness.store.loadExercises().count == 2)
    }

    @Test func addNewCardioExercise_mapsStrengthModalityToCardioAndPersists() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        var exercises: [Exercise] = []
        let metadata = CardioExerciseMetadata(activityKind: .cycle, primaryMetric: .time, equipment: .bike)

        let created = harness.service.addNewCardioExercise(
            name: "Custom Bike",
            description: "zone 2",
            modality: .strength,
            metadata: metadata,
            into: &exercises
        )

        #expect(created.isCustom)
        #expect(created.modality == .cardio)
        #expect(created.targetedMuscles == [.other])
        #expect(created.cardioMetadata == metadata)
        #expect(harness.store.loadExercises().first?.id == created.id)
    }

    @Test func addNewCardioExercise_keepsHybridModality() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        var exercises: [Exercise] = []

        let created = harness.service.addNewCardioExercise(
            name: "Hybrid Row",
            description: "",
            modality: .hybrid,
            metadata: CardioExerciseMetadata(activityKind: .row, primaryMetric: .distance, equipment: .rower),
            into: &exercises
        )

        #expect(created.modality == .hybrid)
    }

    @Test func updateExercise_replacesMatchingRowAndIgnoresUnknownId() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        var exercises: [Exercise] = []
        var created = harness.service.addNewExercise(
            name: "Editable Lift",
            description: "before",
            muscles: [.quads],
            into: &exercises
        )
        created.description = "after"

        #expect(harness.service.updateExercise(created, in: &exercises))
        #expect(exercises.first?.description == "after")

        let unknown = Exercise(
            id: UUID(),
            name: "Missing",
            description: "",
            targetedMuscles: [.chest],
            isCustom: true
        )
        #expect(harness.service.updateExercise(unknown, in: &exercises) == false)
        #expect(exercises.count == 1)
        #expect(exercises.first?.description == "after")
    }

    @Test func removeGlobalExercise_deletesKnownIdAndUnknownIdIsNoOp() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        var exercises: [Exercise] = []
        let keep = harness.service.addNewExercise(
            name: "Keep Lift",
            description: "",
            muscles: [.chest],
            into: &exercises
        )
        let doomed = harness.service.addNewExercise(
            name: "Doomed Lift",
            description: "",
            muscles: [.lats],
            into: &exercises
        )

        harness.service.removeGlobalExercise(doomed, from: &exercises)
        #expect(exercises.map(\.id) == [keep.id])

        let unknown = Exercise(
            id: UUID(),
            name: "Ghost",
            description: "",
            targetedMuscles: [.other],
            isCustom: true
        )
        harness.service.removeGlobalExercise(unknown, from: &exercises)
        #expect(exercises.map(\.id) == [keep.id])
    }

    // MARK: - Local display names

    @Test func displayNames_setClearAndResolvedFallback() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        var exercises: [Exercise] = []
        var localNames: [UUID: String] = [:]
        let exercise = harness.service.addNewExercise(
            name: "Display Lift",
            description: "",
            muscles: [.chest],
            into: &exercises
        )

        harness.service.setLocalExerciseDisplayName(
            for: exercise.id,
            customName: "  Arena Bench  ",
            globalExercises: exercises,
            localNames: &localNames
        )
        #expect(harness.service.hasLocalDisplayName(for: exercise.id, in: localNames))
        #expect(
            harness.service.resolvedDisplayName(
                for: exercise,
                globalExercises: exercises,
                localNames: localNames
            ) == "Arena Bench"
        )
        #expect(harness.store.loadDisplayNames()[exercise.id] == "Arena Bench")

        harness.service.setLocalExerciseDisplayName(
            for: exercise.id,
            customName: "display lift",
            globalExercises: exercises,
            localNames: &localNames
        )
        #expect(!harness.service.hasLocalDisplayName(for: exercise.id, in: localNames))
        #expect(
            harness.service.resolvedDisplayName(
                for: exercise,
                globalExercises: exercises,
                localNames: localNames
            ) == "Display Lift"
        )

        harness.service.setLocalExerciseDisplayName(
            for: exercise.id,
            customName: "Alias",
            globalExercises: exercises,
            localNames: &localNames
        )
        harness.service.clearLocalExerciseDisplayName(for: exercise.id, localNames: &localNames)
        #expect(!harness.service.hasLocalDisplayName(for: exercise.id, in: localNames))
        #expect(harness.store.loadDisplayNames()[exercise.id] == nil)
        #expect(
            harness.service.resolvedDisplayName(
                for: exercise,
                globalExercises: exercises,
                localNames: localNames
            ) == "Display Lift"
        )
    }

    @Test func setLocalExerciseDisplayName_unknownIdIsNoOp() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        var localNames: [UUID: String] = [:]
        harness.service.setLocalExerciseDisplayName(
            for: UUID(),
            customName: "Nope",
            globalExercises: [],
            localNames: &localNames
        )
        #expect(localNames.isEmpty)
        #expect(harness.store.loadDisplayNames().isEmpty)
    }

    @Test func displayName_snapshotFallsBackToLoggedNameThenExerciseLabel() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        let snapshot = ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: "Logged Name")
        #expect(
            harness.service.displayName(for: snapshot, globalExercises: [], localNames: [:]) == "Logged Name"
        )

        let blank = ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: "   ")
        #expect(
            harness.service.displayName(for: blank, globalExercises: [], localNames: [:]) == "Exercise"
        )
    }

    // MARK: - Seeding and one-time flags

    @Test func preloadFullExerciseLibrary_seedsStrengthCatalogAndSetupOptions() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        var exercises: [Exercise] = []

        harness.service.preloadFullExerciseLibrary(into: &exercises)

        #expect(exercises.count >= 150)
        #expect(exercises.allSatisfy { $0.modality == .strength && !$0.isCustom })
        #expect(Set(StrengthExerciseSeed.originalBuiltInNames).isSubset(of: Set(exercises.map(\.name))))
        #expect(harness.store.loadExercises().count == exercises.count)
        let tBar = exercises.first { $0.name == "T-Bar Row" }
        #expect(tBar?.configurationOptions.isEmpty == false)
    }

    @Test func mergeBuiltInStrengthExerciseLibraryIfNeeded_isIdempotentAndPreservesCustomRows() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        var exercises = Array(StrengthExerciseSeed.allExercises().prefix(53))
        let custom = Exercise(
            id: UUID(),
            name: "Backyard Sandbag Carry",
            description: "custom",
            targetedMuscles: [.core],
            isCustom: true
        )
        exercises.append(custom)

        harness.service.mergeBuiltInStrengthExerciseLibraryIfNeeded(in: &exercises)
        let afterFirst = exercises.count
        #expect(afterFirst >= 151)
        #expect(exercises.contains { $0.id == custom.id && $0.isCustom })

        harness.service.mergeBuiltInStrengthExerciseLibraryIfNeeded(in: &exercises)
        #expect(exercises.count == afterFirst)
        #expect(exercises.filter { $0.name == custom.name }.count == 1)
    }

    @Test func preloadCardioExerciseLibraryIfNeeded_setsFlagAndDoesNotDuplicate() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        var exercises: [Exercise] = []
        let key = CardioExerciseSeed.completedUserDefaultsKey

        #expect(!harness.defaults.bool(forKey: key))
        harness.service.preloadCardioExerciseLibraryIfNeeded(in: &exercises)
        let afterFirst = exercises.count
        #expect(afterFirst >= 50)
        #expect(harness.defaults.bool(forKey: key))

        harness.service.preloadCardioExerciseLibraryIfNeeded(in: &exercises)
        #expect(exercises.count == afterFirst)
        #expect(Set(exercises.map(\.id)).count == exercises.count)
    }

    @Test func preloadCardioExerciseLibraryIfNeeded_readdsMissingSeedRowsEvenWhenFlagIsSet() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        var exercises: [Exercise] = []
        harness.service.preloadCardioExerciseLibraryIfNeeded(in: &exercises)
        let seedId = CardioExerciseSeed.allExercises().first!.id
        exercises.removeAll { $0.id == seedId }
        let afterRemoval = exercises.count

        harness.service.preloadCardioExerciseLibraryIfNeeded(in: &exercises)
        #expect(exercises.count == afterRemoval + 1)
        #expect(exercises.contains { $0.id == seedId })
        #expect(harness.defaults.bool(forKey: CardioExerciseSeed.completedUserDefaultsKey))
    }

    @Test func seedExerciseSetupOptionsIfNeeded_runsOnceThenHonorsFlag() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        var exercises = StrengthExerciseSeed.allExercises()
        for i in exercises.indices {
            exercises[i].configurationOptions = []
        }
        let key = ExerciseSetupOptionSeed.completedUserDefaultsKey

        harness.service.seedExerciseSetupOptionsIfNeeded(in: &exercises)
        #expect(harness.defaults.bool(forKey: key))
        #expect(exercises.first { $0.name == "T-Bar Row" }?.configurationOptions.isEmpty == false)

        for i in exercises.indices {
            exercises[i].configurationOptions = []
        }
        harness.service.seedExerciseSetupOptionsIfNeeded(in: &exercises)
        #expect(exercises.first { $0.name == "T-Bar Row" }?.configurationOptions.isEmpty == true)
    }

    @Test func migrateLegacyCustomExercises_marksUnknownBuiltInNamesCustom() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        var exercises = [
            Exercise(id: UUID(), name: "Barbell Bench Press", description: "", targetedMuscles: [.chest], isCustom: false),
            Exercise(id: UUID(), name: "Legacy Garage Lift", description: "", targetedMuscles: [.chest], isCustom: false)
        ]

        harness.service.migrateLegacyCustomExercises(in: &exercises)

        #expect(exercises.first { $0.name == "Barbell Bench Press" }?.isCustom == false)
        #expect(exercises.first { $0.name == "Legacy Garage Lift" }?.isCustom == true)
        #expect(harness.store.loadExercises().first { $0.name == "Legacy Garage Lift" }?.isCustom == true)
    }

    @Test func backfillStrengthExerciseMetadataIfNeeded_setsFlagAndSkipsCustomRows() throws {
        let harness = try Harness.make()
        defer { harness.cleanup() }
        var exercises = [
            Exercise(
                id: UUID(),
                name: "Barbell Bench Press",
                description: "",
                targetedMuscles: [.chest],
                isCustom: false,
                exerciseRole: .accessory,
                movementPattern: nil
            ),
            Exercise(
                id: UUID(),
                name: "Custom Bench",
                description: "",
                targetedMuscles: [.chest],
                isCustom: true,
                exerciseRole: .accessory,
                movementPattern: nil
            )
        ]
        let key = "fitlog.strengthExerciseMetadataV1"

        harness.service.backfillStrengthExerciseMetadataIfNeeded(in: &exercises)
        #expect(harness.defaults.bool(forKey: key))
        #expect(exercises[0].exerciseRole != .accessory || exercises[0].movementPattern != nil)
        #expect(exercises[1].exerciseRole == .accessory)
        #expect(exercises[1].movementPattern == nil)

        exercises[0].exerciseRole = .accessory
        exercises[0].movementPattern = nil
        harness.service.backfillStrengthExerciseMetadataIfNeeded(in: &exercises)
        #expect(exercises[0].exerciseRole == .accessory)
        #expect(exercises[0].movementPattern == nil)
    }

    // MARK: - Persistence failure reporting

    @Test func saveExercises_reportsFailureWhenStoreCannotPersist() throws {
        let defaults = Harness.makeDefaults()
        defer { Harness.cleanup(defaults) }
        let disk = try DataManagerTestSupport.diskContainer()
        defer {
            restoreStoreWritable(at: disk.directory)
            DataManagerTestSupport.removeItem(at: disk.directory)
        }

        let reporter = PersistenceFailureReporter()
        let store = ExerciseStore(modelContext: ModelContext(disk.container))
        let service = ExerciseLibraryService(
            store: store,
            failureReporter: reporter,
            userDefaults: defaults.suite
        )
        var exercises: [Exercise] = []
        let seeded = service.addNewExercise(
            name: "Persisted Lift",
            description: "",
            muscles: [.chest],
            into: &exercises
        )
        #expect(seeded.name == "Persisted Lift")
        #expect(reporter.alertMessage == nil)

        try makeStoreReadOnly(at: disk.directory)

        let created = service.addNewExercise(
            name: "Unsaved Lift",
            description: "",
            muscles: [.lats],
            into: &exercises
        )

        #expect(created.name == "Unsaved Lift")
        #expect(exercises.count == 2)
        #expect(reporter.alertMessage == "Could not save exercises. Your last change may not persist after you quit the app.")
        #expect(service.saveExercises(exercises) == false)
    }

    private func makeStoreReadOnly(at directory: URL) throws {
        let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )
        while let item = enumerator?.nextObject() as? URL {
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o444],
                ofItemAtPath: item.path
            )
        }
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o555],
            ofItemAtPath: directory.path
        )
    }

    private func restoreStoreWritable(at directory: URL) {
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o755],
            ofItemAtPath: directory.path
        )
        let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )
        while let item = enumerator?.nextObject() as? URL {
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o644],
                ofItemAtPath: item.path
            )
        }
    }

    // MARK: - Façade parity

    @Test func facade_addUpdateDeleteAndDisplayNames_matchServiceBehavior() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)

        let strength = dm.addNewExercise(name: "Facade Lift", description: "custom", muscles: [.quads])
        let duplicate = dm.addNewExercise(name: "Facade Lift", description: "custom", muscles: [.quads])
        let cardio = dm.addNewCardioExercise(
            name: "Facade Bike",
            description: "zone 2",
            modality: .strength,
            metadata: CardioExerciseMetadata(activityKind: .cycle, primaryMetric: .time, equipment: .bike)
        )

        #expect(strength.isCustom)
        #expect(duplicate.id != strength.id)
        #expect(dm.globalExercises.filter { $0.name == "Facade Lift" }.count == 2)
        #expect(cardio.modality == .cardio)

        var edited = strength
        edited.description = "updated"
        dm.updateExercise(edited)
        #expect(dm.globalExercises.first { $0.id == strength.id }?.description == "updated")

        dm.setLocalExerciseDisplayName(for: strength.id, customName: "  Arena Bench  ")
        #expect(dm.hasLocalDisplayName(for: strength.id))
        #expect(dm.resolvedDisplayName(for: strength) == "Arena Bench")

        dm.setLocalExerciseDisplayName(for: strength.id, customName: "facade lift")
        #expect(!dm.hasLocalDisplayName(for: strength.id))
        #expect(dm.resolvedDisplayName(for: strength) == "Facade Lift")

        dm.setLocalExerciseDisplayName(for: strength.id, customName: "Alias")
        dm.deleteGlobalExercise(strength)
        #expect(!dm.globalExercises.contains { $0.id == strength.id })
        #expect(!dm.hasLocalDisplayName(for: strength.id))

        let unknown = Exercise(
            id: UUID(),
            name: "Missing Facade",
            description: "",
            targetedMuscles: [.other],
            isCustom: true
        )
        let beforeUnknownDelete = dm.globalExercises.map(\.id)
        dm.deleteGlobalExercise(unknown)
        #expect(dm.globalExercises.map(\.id) == beforeUnknownDelete)

        let reloaded = DataManager(modelContainer: container)
        #expect(reloaded.globalExercises.contains { $0.id == duplicate.id })
        #expect(reloaded.globalExercises.contains { $0.id == cardio.id })
        #expect(!reloaded.globalExercises.contains { $0.id == strength.id })
    }

    @Test func facade_coldStartSeedsLibraryAndReloadDoesNotDuplicate() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        let container = try DataManagerTestSupport.inMemoryContainer()
        let first = DataManagerTestSupport.makeManager(container: container)
        let strengthCount = first.globalExercises.filter { $0.modality == .strength && !$0.isCustom }.count
        let cardioCount = first.globalExercises.filter { $0.modality == .cardio || $0.modality == .hybrid }.count
        #expect(strengthCount >= 150)
        #expect(cardioCount >= 50)

        let second = DataManager(modelContainer: container)
        #expect(second.globalExercises.filter { $0.modality == .strength && !$0.isCustom }.count == strengthCount)
        #expect(Set(second.globalExercises.map(\.id)).count == second.globalExercises.count)
    }
}

@MainActor
private struct Harness {
    let container: ModelContainer
    let store: ExerciseStore
    let reporter: PersistenceFailureReporter
    let defaults: UserDefaults
    let suiteName: String
    let service: ExerciseLibraryService

    static func make() throws -> Harness {
        let defaults = makeDefaults()
        let container = try DataManagerTestSupport.inMemoryContainer()
        let store = ExerciseStore(modelContext: ModelContext(container))
        let reporter = PersistenceFailureReporter()
        let service = ExerciseLibraryService(
            store: store,
            failureReporter: reporter,
            userDefaults: defaults.suite
        )
        return Harness(
            container: container,
            store: store,
            reporter: reporter,
            defaults: defaults.suite,
            suiteName: defaults.name,
            service: service
        )
    }

    static func makeDefaults() -> (suite: UserDefaults, name: String) {
        let name = "ExerciseLibraryServiceTests.\(UUID().uuidString)"
        let suite = UserDefaults(suiteName: name)!
        suite.removePersistentDomain(forName: name)
        return (suite, name)
    }

    static func cleanup(_ defaults: (suite: UserDefaults, name: String)) {
        defaults.suite.removePersistentDomain(forName: defaults.name)
    }

    func cleanup() {
        defaults.removePersistentDomain(forName: suiteName)
    }
}

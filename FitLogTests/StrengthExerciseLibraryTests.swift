//
//  StrengthExerciseLibraryTests.swift
//  FitLogTests
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite(.serialized)
struct StrengthExerciseLibraryTests {

    @Test func builtInCatalog_hasAtLeast150StrengthExercises() {
        let catalog = StrengthExerciseSeed.allExercises()
        #expect(catalog.count >= 150)
        #expect(catalog.allSatisfy { $0.modality == .strength })
        #expect(Set(StrengthExerciseSeed.originalBuiltInNames).isSubset(of: Set(catalog.map(\.name))))
        #expect(StrengthExerciseSeed.originalBuiltInNames.count == 53)
    }

    @Test func builtInCatalog_hasUniqueNamesAndIDs() {
        let catalog = StrengthExerciseSeed.allExercises()
        let names = catalog.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        #expect(Set(names).count == names.count)
        #expect(Set(catalog.map(\.id)).count == catalog.count)
        #expect(catalog.allSatisfy { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        #expect(catalog.allSatisfy { !$0.targetedMuscles.isEmpty })
    }

    @Test func builtInCatalog_hasRolePatternAndWarmupCoverage() {
        let catalog = StrengthExerciseSeed.allExercises()
        var kinds = Set<WarmupEquipmentKind>()
        for exercise in catalog {
            #expect(StrengthExerciseMetadataCatalog.byName[exercise.name] != nil)
            #expect(exercise.movementPattern != nil)
            kinds.insert(WarmupSetCalculator.equipmentKind(for: exercise, workingWeightLb: 50))
            kinds.insert(WarmupSetCalculator.equipmentKind(for: exercise, workingWeightLb: 0))
        }
        #expect(kinds.contains(.barbell))
        #expect(kinds.contains(.dumbbellOrKettlebell))
        #expect(kinds.contains(.machineOrCable))
        #expect(kinds.contains(.bodyweight))
    }

    @Test func merge_isIdempotentAndPreservesCustomExercises() {
        var library = Array(StrengthExerciseSeed.allExercises().prefix(53))
        let originalIDs = Dictionary(uniqueKeysWithValues: library.map { ($0.name, $0.id) })
        let custom = Exercise(
            id: UUID(),
            name: "Garage Pin Press",
            description: "Custom",
            targetedMuscles: [.chest],
            isCustom: true
        )
        library.append(custom)

        #expect(StrengthExerciseSeed.merge(into: &library))
        #expect(library.count >= 151)
        #expect(library.contains { $0.id == custom.id && $0.isCustom })
        for (name, id) in originalIDs {
            #expect(library.first { $0.name == name }?.id == id)
        }

        let afterFirst = library.count
        #expect(StrengthExerciseSeed.merge(into: &library) == false)
        #expect(library.count == afterFirst)
        #expect(library.filter { $0.name == custom.name }.count == 1)
        #expect(Set(library.map { $0.name.lowercased() }).count == library.count)
    }

    @Test @MainActor func dataManager_seedsExpandedLibraryAndDoesNotDuplicateOnReload() throws {
        let container = try makeInMemoryContainer()
        let first = DataManager(modelContainer: container)
        let strength = first.globalExercises.filter { $0.modality == .strength && !$0.isCustom }
        #expect(strength.count >= 150)
        #expect(Set(StrengthExerciseSeed.originalBuiltInNames).isSubset(of: Set(strength.map(\.name))))

        let custom = first.addNewExercise(
            name: "Backyard Sandbag Carry",
            description: "Custom carry",
            muscles: [.core, .forearms]
        )
        #expect(custom.isCustom)

        let second = DataManager(modelContainer: container)
        let names = second.globalExercises.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        #expect(Set(names).count == names.count)
        #expect(second.globalExercises.contains { $0.id == custom.id && $0.isCustom })
        #expect(second.globalExercises.filter { $0.modality == .strength && !$0.isCustom }.count >= 150)
    }

    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [config])
    }
}

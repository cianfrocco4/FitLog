//
//  UserDefaultsLoadIncrementStoreTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite(.serialized)
struct UserDefaultsLoadIncrementStoreTests {

    @Test func roundTripPersistenceInIsolatedSuite() throws {
        let (defaults, suite) = makeSuite()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = UserDefaultsLoadIncrementStore(defaults: defaults)
        let exerciseId = UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!
        try store.setEquipmentOverride(2.5, for: .barbell, unit: .pounds)
        try store.setExerciseOverride(1.25, for: exerciseId, unit: .kilograms)

        let reloaded = UserDefaultsLoadIncrementStore(defaults: defaults)
        #expect(reloaded.loadEnvelope().schemaVersion == 1)
        #expect(reloaded.equipmentOverride(for: .barbell, unit: .pounds) == 2.5)
        #expect(reloaded.exerciseOverride(for: exerciseId, unit: .kilograms) == 1.25)
        #expect(reloaded.equipmentOverride(for: .barbell, unit: .kilograms) == nil)
        #expect(reloaded.exerciseOverride(for: exerciseId, unit: .pounds) == nil)
    }

    @Test func snapshotHonorsExerciseThenEquipmentThenDefaultPrecedence() throws {
        let (defaults, suite) = makeSuite()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = UserDefaultsLoadIncrementStore(defaults: defaults)
        let curl = Exercise(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!,
            name: "Dumbbell Curl",
            description: "Dumbbell curl",
            targetedMuscles: [.biceps]
        )
        try store.setEquipmentOverride(2.5, for: .dumbbell, unit: .pounds)
        var snapshot = store.currentConfiguration()
        #expect(
            EquipmentLoadIncrementResolver.resolvedIncrementDisplay(
                exercise: curl,
                unit: .pounds,
                configuration: snapshot
            ) == 2.5
        )

        try store.setExerciseOverride(1.0, for: curl.id, unit: .pounds)
        snapshot = store.currentConfiguration()
        #expect(
            EquipmentLoadIncrementResolver.resolvedIncrementDisplay(
                exercise: curl,
                unit: .pounds,
                configuration: snapshot
            ) == 1.0
        )

        try store.removeExerciseOverride(for: curl.id, unit: .pounds)
        snapshot = store.currentConfiguration()
        #expect(
            EquipmentLoadIncrementResolver.resolvedIncrementDisplay(
                exercise: curl,
                unit: .pounds,
                configuration: snapshot
            ) == 2.5
        )
    }

    @Test func poundAndKilogramOverridesDoNotCollide() throws {
        let (defaults, suite) = makeSuite()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = UserDefaultsLoadIncrementStore(defaults: defaults)
        try store.setEquipmentOverride(2.5, for: .dumbbell, unit: .pounds)
        try store.setEquipmentOverride(1.0, for: .dumbbell, unit: .kilograms)

        #expect(store.equipmentOverride(for: .dumbbell, unit: .pounds) == 2.5)
        #expect(store.equipmentOverride(for: .dumbbell, unit: .kilograms) == 1.0)

        try store.removeEquipmentOverride(for: .dumbbell, unit: .pounds)
        #expect(store.equipmentOverride(for: .dumbbell, unit: .pounds) == nil)
        #expect(store.equipmentOverride(for: .dumbbell, unit: .kilograms) == 1.0)
    }

    @Test func invalidIncrementsAreRejectedAndNotPersisted() throws {
        let (defaults, suite) = makeSuite()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = UserDefaultsLoadIncrementStore(defaults: defaults)
        #expect(throws: LoadIncrementStoreError.invalidIncrement) {
            try store.setEquipmentOverride(0, for: .barbell, unit: .pounds)
        }
        #expect(throws: LoadIncrementStoreError.invalidIncrement) {
            try store.setEquipmentOverride(-2.5, for: .barbell, unit: .pounds)
        }
        #expect(throws: LoadIncrementStoreError.invalidIncrement) {
            try store.setExerciseOverride(.nan, for: UUID(), unit: .pounds)
        }
        #expect(throws: LoadIncrementStoreError.invalidIncrement) {
            try store.setExerciseOverride(.infinity, for: UUID(), unit: .kilograms)
        }
        #expect(store.currentConfiguration() == .default)
        #expect(defaults.data(forKey: UserDefaultsLoadIncrementStore.storageKey) == nil)
    }

    @Test func corruptJSONFallsBackToDefaultsWithoutCrashing() {
        let (defaults, suite) = makeSuite()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Data("not-json".utf8), forKey: UserDefaultsLoadIncrementStore.storageKey)

        let store = UserDefaultsLoadIncrementStore(defaults: defaults)
        #expect(store.loadEnvelope() == .empty)
        #expect(store.currentConfiguration() == .default)
    }

    @Test func futureSchemaVersionFallsBackToDefaults() {
        let (defaults, suite) = makeSuite()
        defer { defaults.removePersistentDomain(forName: suite) }
        let json = """
        {"schemaVersion":99,"equipmentOverrides":{"barbell":{"pounds":2.5}},"exerciseOverrides":{}}
        """
        defaults.set(Data(json.utf8), forKey: UserDefaultsLoadIncrementStore.storageKey)

        let store = UserDefaultsLoadIncrementStore(defaults: defaults)
        #expect(store.currentConfiguration() == .default)
        #expect(store.equipmentOverride(for: .barbell, unit: .pounds) == nil)
    }

    @Test func resetAllClearsOverrides() throws {
        let (defaults, suite) = makeSuite()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = UserDefaultsLoadIncrementStore(defaults: defaults)
        try store.setEquipmentOverride(10, for: .cableMachineStack, unit: .pounds)
        store.resetAll()
        #expect(store.currentConfiguration() == .default)
        #expect(defaults.data(forKey: UserDefaultsLoadIncrementStore.storageKey) == nil)
    }

    private func makeSuite() -> (UserDefaults, String) {
        let suite = "fitlog.tests.loadIncrements.\(UUID().uuidString)"
        return (UserDefaults(suiteName: suite)!, suite)
    }
}

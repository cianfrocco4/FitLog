//
//  LoadIncrementSettingsPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct LoadIncrementSettingsPresentationTests {
    @Test func equipmentRowsCoverEveryProfileAndHonorDisplayUnit() {
        let rows = LoadIncrementSettingsPresentation.equipmentRows(
            unit: .pounds,
            configuration: .default
        )
        #expect(rows.map(\.profile) == LoadEquipmentProfile.allCases)
        #expect(rows.first { $0.profile == .barbell }?.increment == 5.0)
        #expect(rows.first { $0.profile == .cableMachineStack }?.increment == 10.0)
        #expect(rows.allSatisfy { !$0.isCustom })
        #expect(rows.first { $0.profile == .barbell }?.incrementLabel == "5 lb")

        let kgRows = LoadIncrementSettingsPresentation.equipmentRows(
            unit: .kilograms,
            configuration: .default
        )
        #expect(kgRows.first { $0.profile == .barbell }?.increment == 2.5)
        #expect(kgRows.first { $0.profile == .cableMachineStack }?.increment == 5.0)
        #expect(kgRows.first { $0.profile == .kettlebell }?.increment == 4.0)
        #expect(kgRows.first { $0.profile == .kettlebell }?.incrementLabel == "4 kg")
    }

    @Test func customEquipmentOverrideReplacesDefaultForThatUnitOnly() {
        var configuration = LoadIncrementConfiguration.default
        configuration.equipmentOverrides[.dumbbell] = UnitAwareIncrement(pounds: 2.5, kilograms: nil)

        let lb = LoadIncrementSettingsPresentation.equipmentRows(unit: .pounds, configuration: configuration)
        #expect(lb.first { $0.profile == .dumbbell }?.increment == 2.5)
        #expect(lb.first { $0.profile == .dumbbell }?.isCustom == true)
        #expect(lb.first { $0.profile == .dumbbell }?.incrementLabel == "2.5 lb")

        let kg = LoadIncrementSettingsPresentation.equipmentRows(unit: .kilograms, configuration: configuration)
        #expect(kg.first { $0.profile == .dumbbell }?.increment == 2.5)
        #expect(kg.first { $0.profile == .dumbbell }?.isCustom == false)
    }

    @Test func parseIncrementAcceptsPositiveDecimalsAndRejectsInvalidInput() {
        #expect(LoadIncrementSettingsPresentation.parseIncrement("1.25") == 1.25)
        #expect(LoadIncrementSettingsPresentation.parseIncrement(" 2,5 ") == 2.5)
        #expect(LoadIncrementSettingsPresentation.parseIncrement("0") == nil)
        #expect(LoadIncrementSettingsPresentation.parseIncrement("-5") == nil)
        #expect(LoadIncrementSettingsPresentation.parseIncrement("") == nil)
        #expect(LoadIncrementSettingsPresentation.parseIncrement("abc") == nil)
        #expect(LoadIncrementSettingsPresentation.formatIncrement(1.25, unit: .kilograms) == "1.25 kg")
    }

    @Test func exerciseOverrideRowsListSavedLiftsAndKeepOtherUnitOverridesVisible() {
        let benchId = UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!
        let squatId = UUID(uuidString: "FFFFFFFF-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!
        var configuration = LoadIncrementConfiguration.default
        configuration.exerciseOverrides[benchId] = UnitAwareIncrement(pounds: 2.5, kilograms: nil)
        configuration.exerciseOverrides[squatId] = UnitAwareIncrement(pounds: nil, kilograms: 1.25)

        let exercises = [
            LoadIncrementExerciseChoice(id: squatId, name: "Back Squat"),
            LoadIncrementExerciseChoice(id: benchId, name: "Bench Press")
        ]
        let rows = LoadIncrementSettingsPresentation.exerciseOverrideRows(
            unit: .pounds,
            configuration: configuration,
            exercises: exercises
        )
        #expect(rows.map(\.name) == ["Back Squat", "Bench Press"])
        #expect(rows.first { $0.exerciseId == benchId }?.incrementLabel == "2.5 lb")
        #expect(rows.first { $0.exerciseId == squatId }?.incrementLabel == "Other unit")
        #expect(rows.first { $0.exerciseId == squatId }?.hasCurrentUnitOverride == false)
    }

    @Test func addableExercisesSkipCurrentUnitOverridesAndFilterByName() {
        let benchId = UUID()
        let curlId = UUID()
        var configuration = LoadIncrementConfiguration.default
        configuration.exerciseOverrides[benchId] = UnitAwareIncrement(pounds: 2.5, kilograms: nil)

        let exercises = [
            LoadIncrementExerciseChoice(id: benchId, name: "Bench Press"),
            LoadIncrementExerciseChoice(id: curlId, name: "Dumbbell Curl")
        ]
        let addable = LoadIncrementSettingsPresentation.addableExercises(
            exercises: exercises,
            configuration: configuration,
            unit: .pounds,
            query: "curl"
        )
        #expect(addable.map(\.id) == [curlId])
        #expect(LoadIncrementSettingsPresentation.hasAnyOverride(configuration))
        #expect(!LoadIncrementSettingsPresentation.hasAnyOverride(.default))
    }

    @Test func storeRoundTripThroughPresentationSaveAndReset() throws {
        let suite = "LoadIncrementSettingsPresentationTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = UserDefaultsLoadIncrementStore(defaults: defaults)
        try store.setEquipmentOverride(1.25, for: .barbell, unit: .pounds)
        let exerciseId = UUID()
        try store.setExerciseOverride(2.0, for: exerciseId, unit: .pounds)

        var snapshot = store.currentConfiguration()
        let rows = LoadIncrementSettingsPresentation.equipmentRows(unit: .pounds, configuration: snapshot)
        #expect(rows.first { $0.profile == .barbell }?.isCustom == true)
        #expect(LoadIncrementSettingsPresentation.hasAnyOverride(snapshot))

        store.resetAll()
        snapshot = store.currentConfiguration()
        #expect(!LoadIncrementSettingsPresentation.hasAnyOverride(snapshot))
        #expect(
            LoadIncrementSettingsPresentation.equipmentRows(unit: .pounds, configuration: snapshot)
                .first { $0.profile == .barbell }?.increment == 5.0
        )
    }

    @Test func removingExerciseOverrideClearsBothDisplayUnits() throws {
        let suite = "LoadIncrementSettingsPresentationTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = UserDefaultsLoadIncrementStore(defaults: defaults)
        let exerciseId = UUID()
        try store.setExerciseOverride(2.5, for: exerciseId, unit: .pounds)
        try store.setExerciseOverride(1.25, for: exerciseId, unit: .kilograms)

        try store.removeExerciseOverride(for: exerciseId, unit: .pounds)
        try store.removeExerciseOverride(for: exerciseId, unit: .kilograms)

        let snapshot = store.currentConfiguration()
        #expect(snapshot.exerciseOverrides[exerciseId] == nil)
        #expect(
            LoadIncrementSettingsPresentation.exerciseOverrideRows(
                unit: .pounds,
                configuration: snapshot,
                exercises: [LoadIncrementExerciseChoice(id: exerciseId, name: "Bench Press")]
            ).isEmpty
        )
    }

    @Test func clearingCurrentUnitKeepsTheOtherUnitOverride() throws {
        let suite = "LoadIncrementSettingsPresentationTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = UserDefaultsLoadIncrementStore(defaults: defaults)
        let exerciseId = UUID()
        try store.setExerciseOverride(2.5, for: exerciseId, unit: .pounds)
        try store.setExerciseOverride(1.25, for: exerciseId, unit: .kilograms)
        try store.removeExerciseOverride(for: exerciseId, unit: .pounds)

        let snapshot = store.currentConfiguration()
        #expect(snapshot.exerciseOverride(for: exerciseId, unit: .pounds) == nil)
        #expect(snapshot.exerciseOverride(for: exerciseId, unit: .kilograms) == 1.25)
        let rows = LoadIncrementSettingsPresentation.exerciseOverrideRows(
            unit: .pounds,
            configuration: snapshot,
            exercises: [LoadIncrementExerciseChoice(id: exerciseId, name: "Bench Press")]
        )
        #expect(rows.count == 1)
        #expect(rows.first?.incrementLabel == "Other unit")
    }
}

//
//  EquipmentLoadIncrementResolverTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct EquipmentLoadIncrementResolverTests {

    @Test func classificationReusesEquipmentFilterAcrossCommonExercises() {
        #expect(EquipmentLoadIncrementResolver.profile(for: exercise("Barbell Bench Press", "Flat barbell bench press")) == .barbell)
        #expect(EquipmentLoadIncrementResolver.profile(for: exercise("Dumbbell Bench Press", "Flat dumbbell press")) == .dumbbell)
        #expect(EquipmentLoadIncrementResolver.profile(for: exercise("Seated Cable Row", "Mid-back cable row")) == .cableMachineStack)
        #expect(EquipmentLoadIncrementResolver.profile(for: exercise("Leg Press", "45° or horizontal leg press")) == .cableMachineStack)
        #expect(EquipmentLoadIncrementResolver.profile(for: exercise("Kettlebell Swing", "Hip-hinge kettlebell swing")) == .kettlebell)
        #expect(EquipmentLoadIncrementResolver.profile(for: exercise("Smith Machine Bench Press", "Smith machine press")) == .smithPlateLoaded)
        #expect(EquipmentLoadIncrementResolver.profile(for: exercise("Pull-Up", "Strict wide-grip pull-up")) == .bodyweightAssisted)
        #expect(EquipmentLoadIncrementResolver.profile(for: exercise("Assisted Pull-Up", "Band assisted pull-up")) == .bodyweightAssisted)
        #expect(EquipmentLoadIncrementResolver.profile(for: exercise("Custom Carry", "Unspecified implement")) == .fallback)

        #expect(ExerciseEquipmentFilter.matches(exercise("Barbell Bench Press", "Flat barbell bench press"), chip: .barbell))
        #expect(ExerciseEquipmentFilter.matches(exercise("Dumbbell Bench Press", "Flat dumbbell press"), chip: .dumbbell))
        #expect(ExerciseEquipmentFilter.matches(exercise("Seated Cable Row", "Mid-back cable row"), chip: .cable))
        #expect(ExerciseEquipmentFilter.matches(exercise("Leg Press", "45° or horizontal leg press"), chip: .machine))
        #expect(ExerciseEquipmentFilter.matches(exercise("Kettlebell Swing", "Hip-hinge kettlebell swing"), chip: .kettlebell))
        #expect(ExerciseEquipmentFilter.matches(exercise("Pull-Up", "Strict wide-grip pull-up"), chip: .bodyweight))
    }

    @Test func defaultIncrementsMatchLoggingConventionsForPoundsAndKilograms() {
        #expect(EquipmentLoadIncrementResolver.defaultIncrement(for: .barbell, unit: .pounds) == 5.0)
        #expect(EquipmentLoadIncrementResolver.defaultIncrement(for: .dumbbell, unit: .pounds) == 5.0)
        #expect(EquipmentLoadIncrementResolver.defaultIncrement(for: .cableMachineStack, unit: .pounds) == 10.0)
        #expect(EquipmentLoadIncrementResolver.defaultIncrement(for: .kettlebell, unit: .pounds) == 5.0)
        #expect(EquipmentLoadIncrementResolver.defaultIncrement(for: .smithPlateLoaded, unit: .pounds) == 5.0)
        #expect(EquipmentLoadIncrementResolver.defaultIncrement(for: .bodyweightAssisted, unit: .pounds) == 5.0)
        #expect(EquipmentLoadIncrementResolver.defaultIncrement(for: .fallback, unit: .pounds) == 5.0)

        #expect(EquipmentLoadIncrementResolver.defaultIncrement(for: .barbell, unit: .kilograms) == 2.5)
        #expect(EquipmentLoadIncrementResolver.defaultIncrement(for: .dumbbell, unit: .kilograms) == 2.5)
        #expect(EquipmentLoadIncrementResolver.defaultIncrement(for: .cableMachineStack, unit: .kilograms) == 5.0)
        #expect(EquipmentLoadIncrementResolver.defaultIncrement(for: .kettlebell, unit: .kilograms) == 4.0)
        #expect(EquipmentLoadIncrementResolver.defaultIncrement(for: .smithPlateLoaded, unit: .kilograms) == 2.5)
        #expect(EquipmentLoadIncrementResolver.defaultIncrement(for: .fallback, unit: .kilograms) == 2.5)
    }

    @Test func overridePrecedenceIsExerciseThenEquipmentThenDefault() {
        let curl = exercise("Dumbbell Curl", "Dumbbell curl", id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!)
        var configuration = LoadIncrementConfiguration.default
        #expect(
            EquipmentLoadIncrementResolver.resolvedIncrementDisplay(
                exercise: curl,
                unit: .pounds,
                configuration: configuration
            ) == 5.0
        )

        configuration.equipmentOverrides[.dumbbell] = UnitAwareIncrement(pounds: 2.5, kilograms: nil)
        #expect(
            EquipmentLoadIncrementResolver.resolvedIncrementDisplay(
                exercise: curl,
                unit: .pounds,
                configuration: configuration
            ) == 2.5
        )

        configuration.exerciseOverrides[curl.id] = UnitAwareIncrement(pounds: 1.25, kilograms: nil)
        #expect(
            EquipmentLoadIncrementResolver.resolvedIncrementDisplay(
                exercise: curl,
                unit: .pounds,
                configuration: configuration
            ) == 1.25
        )
        #expect(
            EquipmentLoadIncrementResolver.resolvedIncrementDisplay(
                exercise: curl,
                unit: .kilograms,
                configuration: configuration
            ) == 2.5
        )
    }

    @Test func snapNearestFloorAndCeilingOntoLoadableIncrements() {
        #expect(EquipmentLoadIncrementResolver.snapDisplay(42.5, increment: 5, mode: .nearest) == 45)
        #expect(EquipmentLoadIncrementResolver.snapDisplay(42.5, increment: 5, mode: .floor) == 40)
        #expect(EquipmentLoadIncrementResolver.snapDisplay(42.5, increment: 5, mode: .ceiling) == 45)
        #expect(EquipmentLoadIncrementResolver.snapDisplay(137.3, increment: 5, mode: .nearest) == 135)
    }

    @Test func earnedIncreaseNeverRoundsDownToCurrentOrBelow() {
        let dumbbell = exercise("Dumbbell Bench Press", "Flat dumbbell press")
        let snapped = EquipmentLoadIncrementResolver.snapStoredPounds(
            42.5,
            exercise: dumbbell,
            unit: .pounds,
            mode: .nearest,
            currentWeightLb: 42.5,
            increaseEarned: true
        )
        #expect(snapped > 42.5)
        #expect(abs(snapped - 45) < 0.001)
    }

    @Test func snapRejectsNonFiniteAndNegativeTargets() {
        let bench = exercise("Barbell Bench Press", "Flat barbell bench press")
        #expect(
            EquipmentLoadIncrementResolver.snapStoredPounds(
                .nan,
                exercise: bench,
                unit: .pounds
            ) == 0
        )
        #expect(
            EquipmentLoadIncrementResolver.snapStoredPounds(
                .infinity,
                exercise: bench,
                unit: .pounds
            ) == 0
        )
        #expect(
            EquipmentLoadIncrementResolver.snapStoredPounds(
                -20,
                exercise: bench,
                unit: .pounds
            ) == 0
        )
    }

    @Test func positiveLightLoadsDoNotFloorToZero() {
        let cable = exercise("Seated Cable Row", "Mid-back cable row")
        let reduced = EquipmentLoadIncrementResolver.snapStoredPounds(
            8.8,
            exercise: cable,
            unit: .pounds,
            mode: .floor,
            currentWeightLb: 10
        )
        #expect(reduced > 0)
        #expect(abs(reduced - 10) < 0.001)

        let lightDumbbell = exercise("Dumbbell Curl", "Dumbbell curl")
        let kept = EquipmentLoadIncrementResolver.snapStoredPounds(
            3.6,
            exercise: lightDumbbell,
            unit: .pounds,
            mode: .floor,
            currentWeightLb: 4
        )
        #expect(kept > 0)
        #expect(abs(kept - 4) < 0.001)
    }

    @Test func unweightedBodyweightStaysAtZeroUnlessExternalLoadIsUsed() {
        let pullUp = exercise("Pull-Up", "Strict wide-grip pull-up")
        #expect(
            EquipmentLoadIncrementResolver.snapStoredPounds(
                0,
                exercise: pullUp,
                unit: .pounds,
                currentWeightLb: 0
            ) == 0
        )
        let weighted = EquipmentLoadIncrementResolver.snapStoredPounds(
            27.3,
            exercise: pullUp,
            unit: .pounds,
            currentWeightLb: 25,
            increaseEarned: true
        )
        #expect(weighted > 25)
        #expect(EquipmentLoadIncrementResolver.isLoadable(storedPounds: weighted, exercise: pullUp, unit: .pounds))
    }

    private func exercise(_ name: String, _ description: String, id: UUID = UUID()) -> Exercise {
        Exercise(id: id, name: name, description: description, targetedMuscles: [])
    }
}

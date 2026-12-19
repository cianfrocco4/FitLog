//
//  WarmupSetCalculatorTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct WarmupSetCalculatorTests {

    @Test func roundedStoredPounds_snapsToPlateSteps() {
        #expect(WeightStoreConversion.roundedStoredPounds(191.25, displayUnit: .pounds) == 192.5)
        let kgLoad = WeightStoreConversion.storedPounds(displayValue: 83.2, unit: .kilograms)
        let rounded = WeightStoreConversion.roundedStoredPounds(kgLoad, displayUnit: .kilograms)
        let display = WeightStoreConversion.displayValue(storedPounds: rounded, unit: .kilograms)
        #expect(abs(display - 83.75) < 0.001)
    }

    @Test func barbell225lb_usesHeavyRamp() {
        let result = WarmupSetCalculator.calculate(
            workingWeightLb: 225,
            equipment: .barbell,
            displayUnit: .pounds
        )
        let sets = prescribed(result)
        #expect(sets.map(\.reps) == [10, 5, 3, 2])
        #expect(sets.map(\.weightLb) == [45, 112.5, 157.5, 192.5])
        assertMonotonic(sets, working: 225)
    }

    @Test func barbell100kg_roundsToQuarterKilo() {
        let working = WeightStoreConversion.storedPounds(displayValue: 100, unit: .kilograms)
        let result = WarmupSetCalculator.calculate(
            workingWeightLb: working,
            equipment: .barbell,
            displayUnit: .kilograms
        )
        let sets = prescribed(result)
        #expect(sets.map(\.reps) == [10, 5, 3, 2])
        let displays = sets.map { WeightStoreConversion.displayValue(storedPounds: $0.weightLb, unit: .kilograms) }
        #expect(displays.count == 4)
        #expect(abs(displays[0] - 20) < 0.001)
        #expect(abs(displays[1] - 50) < 0.001)
        #expect(abs(displays[2] - 70) < 0.001)
        #expect(abs(displays[3] - 85) < 0.001)
        for display in displays {
            let steps = display / 1.25
            #expect(abs(steps - steps.rounded()) < 0.001)
        }
        assertMonotonic(sets, working: working)
    }

    @Test func barbellLowReps_finalWarmupIsSingle() {
        let result = WarmupSetCalculator.calculate(
            workingWeightLb: 225,
            equipment: .barbell,
            displayUnit: .pounds,
            workingTargetReps: 3
        )
        let sets = prescribed(result)
        #expect(sets.last?.reps == 1)
        #expect(sets.map(\.reps) == [10, 5, 3, 1])
    }

    @Test func barbell65lb_singleEmptyBarSet() {
        let result = WarmupSetCalculator.calculate(
            workingWeightLb: 65,
            equipment: .barbell,
            displayUnit: .pounds
        )
        let sets = prescribed(result)
        #expect(sets.count == 1)
        #expect(sets[0].weightLb == 45)
        #expect(sets[0].reps == 8)
    }

    @Test func barbell45lb_isLowWorkingWeight() {
        let result = WarmupSetCalculator.calculate(
            workingWeightLb: 45,
            equipment: .barbell,
            displayUnit: .pounds
        )
        guard case .lowWorkingWeight = result else {
            Issue.record("Expected lowWorkingWeight, got \(result)")
            return
        }
    }

    @Test func dumbbell50lb_skipsEmptyBar() {
        let result = WarmupSetCalculator.calculate(
            workingWeightLb: 50,
            equipment: .dumbbellOrKettlebell,
            displayUnit: .pounds
        )
        let sets = prescribed(result)
        #expect(sets.map(\.weightLb) == [25, 35, 42.5])
        #expect(sets.map(\.reps) == [8, 4, 2])
        #expect(sets.allSatisfy { $0.weightLb != 45 })
        assertMonotonic(sets, working: 50)
    }

    @Test func machineUnder15lb_isLowWorkingWeight() {
        let result = WarmupSetCalculator.calculate(
            workingWeightLb: 12.5,
            equipment: .machineOrCable,
            displayUnit: .pounds
        )
        guard case .lowWorkingWeight(let hint) = result else {
            Issue.record("Expected lowWorkingWeight, got \(result)")
            return
        }
        #expect(hint == WarmupSetCalculator.lightLoadHint)
    }

    @Test func bodyweightOrZeroLoad_isUnavailable() {
        let zero = WarmupSetCalculator.calculate(
            workingWeightLb: 0,
            equipment: .barbell,
            displayUnit: .pounds
        )
        #expect(zero == .unavailable(reason: .bodyweightOrZeroLoad))

        let bodyweight = WarmupSetCalculator.calculate(
            workingWeightLb: 25,
            equipment: .bodyweight,
            displayUnit: .pounds
        )
        #expect(bodyweight == .unavailable(reason: .bodyweightOrZeroLoad))
    }

    @Test func rampNeverExceedsFourSetsAndStaysMonotonic() {
        let samples: [(Double, WarmupEquipmentKind)] = [
            (135, .barbell),
            (185, .barbell),
            (315, .barbell),
            (80, .barbell),
            (40, .dumbbellOrKettlebell),
            (70, .machineOrCable),
            (22.5, .dumbbellOrKettlebell)
        ]
        for (weight, equipment) in samples {
            let result = WarmupSetCalculator.calculate(
                workingWeightLb: weight,
                equipment: equipment,
                displayUnit: .pounds
            )
            let sets = prescribed(result)
            #expect(sets.count <= 4)
            if !sets.isEmpty {
                assertMonotonic(sets, working: weight)
            }
        }
    }

    @Test func warmupVolumeIsExcludedWhileDropSetsKeepSegments() {
        let warmup = LoggedSet(
            id: UUID(),
            weight: 135,
            reps: 5,
            restTime: 60,
            timestamp: Date(),
            setType: .warmup
        )
        #expect(warmup.totalVolumeLoad == 0)
        #expect(warmup.countsTowardVolumeTotals == false)
        #expect(warmup.countsTowardLoadPRMetrics == false)
        #expect(warmup.countsTowardRecommendedSets == false)

        let drop = LoggedSet(
            id: UUID(),
            weight: 185,
            reps: 6,
            restTime: 90,
            timestamp: Date(),
            setType: .dropSet,
            dropSegments: [DropSetSegment(weight: 155, reps: 6)]
        )
        #expect(drop.countsTowardVolumeTotals)
        #expect(drop.totalVolumeLoad == 185 * 6 + 155 * 6)
    }

    @Test func equipmentClassification_coversLibraryKinds() {
        let bench = Exercise(id: UUID(), name: "Barbell Bench Press", description: "", targetedMuscles: [.chest])
        let db = Exercise(id: UUID(), name: "Dumbbell Bench Press", description: "", targetedMuscles: [.chest])
        let cable = Exercise(id: UUID(), name: "Cable Crossover", description: "", targetedMuscles: [.chest])
        let pullUp = Exercise(id: UUID(), name: "Pull-Up", description: "", targetedMuscles: [.lats])
        #expect(WarmupSetCalculator.equipmentKind(for: bench, workingWeightLb: 225) == .barbell)
        #expect(WarmupSetCalculator.equipmentKind(for: db, workingWeightLb: 70) == .dumbbellOrKettlebell)
        #expect(WarmupSetCalculator.equipmentKind(for: cable, workingWeightLb: 40) == .machineOrCable)
        #expect(WarmupSetCalculator.equipmentKind(for: pullUp, workingWeightLb: 0) == .bodyweight)
        #expect(WarmupSetCalculator.equipmentKind(for: pullUp) == .bodyweight)

        let nordic = Exercise(id: UUID(), name: "Nordic Hamstring Curl", description: "", targetedMuscles: [.hamstrings])
        #expect(WarmupSetCalculator.equipmentKind(for: nordic, workingWeightLb: 10) == .bodyweight)
        #expect(
            WarmupSetCalculator.calculate(for: nordic, workingWeightLb: 10, displayUnit: .pounds)
                == .unavailable(reason: .bodyweightOrZeroLoad)
        )

        let concentration = Exercise(id: UUID(), name: "Concentration Curl", description: "", targetedMuscles: [.biceps])
        let spider = Exercise(id: UUID(), name: "Spider Curl", description: "", targetedMuscles: [.biceps])
        let hammer = Exercise(id: UUID(), name: "Cross-Body Hammer Curl", description: "", targetedMuscles: [.brachialis])
        #expect(WarmupSetCalculator.equipmentKind(for: concentration, workingWeightLb: 25) == .dumbbellOrKettlebell)
        #expect(WarmupSetCalculator.equipmentKind(for: spider, workingWeightLb: 25) == .dumbbellOrKettlebell)
        #expect(WarmupSetCalculator.equipmentKind(for: hammer, workingWeightLb: 25) == .dumbbellOrKettlebell)

        let legCurl = Exercise(id: UUID(), name: "Lying Leg Curl", description: "", targetedMuscles: [.hamstrings])
        #expect(WarmupSetCalculator.equipmentKind(for: legCurl, workingWeightLb: 50) == .machineOrCable)

        let assisted = Exercise(id: UUID(), name: "Assisted Pull-Up Machine", description: "", targetedMuscles: [.lats])
        let dipMachine = Exercise(id: UUID(), name: "Dip Machine", description: "", targetedMuscles: [.triceps])
        #expect(WarmupSetCalculator.equipmentKind(for: assisted, workingWeightLb: 40) == .machineOrCable)
        #expect(WarmupSetCalculator.equipmentKind(for: dipMachine, workingWeightLb: 50) == .machineOrCable)
        let assistedRamp = WarmupSetCalculator.calculate(for: assisted, workingWeightLb: 40, displayUnit: .pounds)
        guard case .prescribed(let assistedSets) = assistedRamp else {
            Issue.record("Expected machine ramp for assisted pull-up, got \(assistedRamp)")
            return
        }
        #expect(!assistedSets.isEmpty)
    }

    private func prescribed(_ result: WarmupCalculation) -> [WarmupSetPrescription] {
        guard case .prescribed(let sets) = result else {
            Issue.record("Expected prescribed sets, got \(result)")
            return []
        }
        return sets
    }

    private func assertMonotonic(_ sets: [WarmupSetPrescription], working: Double) {
        #expect(sets.count <= 4)
        for index in sets.indices {
            #expect(sets[index].weightLb < working)
            if index > 0 {
                #expect(sets[index].weightLb > sets[index - 1].weightLb)
            }
        }
    }
}

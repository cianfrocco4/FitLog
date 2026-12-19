//
//  WarmupSetCalculator.swift
//  FitLog
//
//  Deterministic warm-up ramp from working load, equipment, and display unit.
//

import Foundation

enum WarmupEquipmentKind: String, Equatable, Sendable, CaseIterable {
    case barbell
    case dumbbellOrKettlebell
    case machineOrCable
    case bodyweight
}

struct WarmupSetPrescription: Equatable, Sendable {
    var weightLb: Double
    var reps: Int
}

enum WarmupUnavailableReason: Equatable, Sendable {
    case bodyweightOrZeroLoad
}

enum WarmupCalculation: Equatable, Sendable {
    case prescribed([WarmupSetPrescription])
    case unavailable(reason: WarmupUnavailableReason)
    case lowWorkingWeight(hint: String?)

    var sets: [WarmupSetPrescription] {
        if case .prescribed(let sets) = self { return sets }
        return []
    }
}

enum WarmupSetCalculator {
    static let lightLoadHint = "Working load is light — 1 quick feeder set is enough."

    static func equipmentKind(
        for exercise: Exercise,
        workingWeightLb: Double? = nil
    ) -> WarmupEquipmentKind {
        if let workingWeightLb, workingWeightLb <= 0 {
            return .bodyweight
        }

        let name = exercise.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if isDumbbellOrKettlebellName(name) {
            return .dumbbellOrKettlebell
        }
        if isBarbellName(name) {
            return .barbell
        }
        if isBodyweightName(name) {
            return .bodyweight
        }
        if isMachineOrCableName(name) {
            return .machineOrCable
        }
        if name.contains("curl") {
            return .dumbbellOrKettlebell
        }

        let pattern = exercise.movementPattern
            ?? StrengthExerciseMetadataCatalog.byName[exercise.name]?.pattern
        if pattern == .carry {
            return .dumbbellOrKettlebell
        }
        if exercise.exerciseRole == .isolation || pattern == .isolation {
            return .dumbbellOrKettlebell
        }
        return .dumbbellOrKettlebell
    }

    static func calculate(
        for exercise: Exercise,
        workingWeightLb: Double,
        displayUnit: WeightDisplayUnit,
        workingTargetReps: Int? = nil
    ) -> WarmupCalculation {
        calculate(
            workingWeightLb: workingWeightLb,
            equipment: equipmentKind(for: exercise, workingWeightLb: workingWeightLb),
            displayUnit: displayUnit,
            workingTargetReps: workingTargetReps
        )
    }

    static func calculate(
        workingWeightLb: Double,
        equipment: WarmupEquipmentKind,
        displayUnit: WeightDisplayUnit,
        workingTargetReps: Int? = nil
    ) -> WarmupCalculation {
        if workingWeightLb <= 0 || equipment == .bodyweight {
            return .unavailable(reason: .bodyweightOrZeroLoad)
        }

        let emptyBarLb = emptyBarStoredPounds(displayUnit: displayUnit)
        let floorLb = equipmentFloorStoredPounds(equipment: equipment, displayUnit: displayUnit)
        let raw: [WarmupSetPrescription]

        switch equipment {
        case .bodyweight:
            return .unavailable(reason: .bodyweightOrZeroLoad)
        case .barbell:
            raw = barbellRamp(
                workingWeightLb: workingWeightLb,
                emptyBarLb: emptyBarLb,
                displayUnit: displayUnit,
                workingTargetReps: workingTargetReps
            )
            if raw.isEmpty {
                return .lowWorkingWeight(hint: nil)
            }
        case .dumbbellOrKettlebell, .machineOrCable:
            if isLightAccessoryLoad(workingWeightLb: workingWeightLb, displayUnit: displayUnit) {
                return .lowWorkingWeight(hint: lightLoadHint)
            }
            raw = accessoryRamp(
                workingWeightLb: workingWeightLb,
                displayUnit: displayUnit
            )
        }

        let cleaned = sanitize(
            raw,
            workingWeightLb: workingWeightLb,
            floorLb: floorLb,
            displayUnit: displayUnit
        )
        if cleaned.isEmpty {
            return .lowWorkingWeight(hint: equipment == .barbell ? nil : lightLoadHint)
        }
        return .prescribed(cleaned)
    }

    // MARK: - Classification

    private static func isDumbbellOrKettlebellName(_ name: String) -> Bool {
        name.contains("dumbbell")
            || name.contains("db ")
            || name.contains("kettlebell")
            || name.contains("kb ")
    }

    private static func isMachineOrCableName(_ name: String) -> Bool {
        let tokens = [
            "machine", "cable", "pulldown", "leg press", "hack squat",
            "smith", "pec deck", "seated row", "extension", "leg curl"
        ]
        return tokens.contains { name.contains($0) }
    }

    private static func isBarbellName(_ name: String) -> Bool {
        let exclusions = ["dumbbell", "smith", "machine", "cable", "kettlebell"]
        if exclusions.contains(where: { name.contains($0) }) {
            return false
        }
        let tokens = [
            "barbell", "bench press", "back squat", "front squat", "deadlift",
            "overhead press", "pendlay", "romanian deadlift"
        ]
        return tokens.contains { name.contains($0) }
    }

    private static func isBodyweightName(_ name: String) -> Bool {
        let tokens = [
            "pull-up", "pull up", "chin-up", "chin up", "dip", "push-up", "push up",
            "plank", "hanging", "inverted row", "nordic", "dead bug", "bird dog",
            "hollow", "ab wheel", "bodyweight"
        ]
        return tokens.contains { name.contains($0) }
    }

    // MARK: - Ramps

    private static func barbellRamp(
        workingWeightLb: Double,
        emptyBarLb: Double,
        displayUnit: WeightDisplayUnit,
        workingTargetReps: Int?
    ) -> [WarmupSetPrescription] {
        if workingWeightLb <= emptyBarLb {
            return []
        }

        if isHeavyBarbell(workingWeightLb: workingWeightLb, displayUnit: displayUnit) {
            let lastReps = (workingTargetReps != nil && workingTargetReps! <= 3) ? 1 : 2
            return [
                WarmupSetPrescription(weightLb: emptyBarLb, reps: 10),
                WarmupSetPrescription(weightLb: workingWeightLb * 0.50, reps: 5),
                WarmupSetPrescription(weightLb: workingWeightLb * 0.70, reps: 3),
                WarmupSetPrescription(weightLb: workingWeightLb * 0.85, reps: lastReps)
            ]
        }

        if isMidBarbell(workingWeightLb: workingWeightLb, displayUnit: displayUnit) {
            return [
                WarmupSetPrescription(weightLb: emptyBarLb, reps: 8),
                WarmupSetPrescription(weightLb: workingWeightLb * 0.70, reps: 3)
            ]
        }

        return [WarmupSetPrescription(weightLb: emptyBarLb, reps: 8)]
    }

    private static func accessoryRamp(
        workingWeightLb: Double,
        displayUnit: WeightDisplayUnit
    ) -> [WarmupSetPrescription] {
        if isHeavyAccessoryLoad(workingWeightLb: workingWeightLb, displayUnit: displayUnit) {
            return [
                WarmupSetPrescription(weightLb: workingWeightLb * 0.50, reps: 8),
                WarmupSetPrescription(weightLb: workingWeightLb * 0.70, reps: 4),
                WarmupSetPrescription(weightLb: workingWeightLb * 0.85, reps: 2)
            ]
        }
        return [
            WarmupSetPrescription(weightLb: workingWeightLb * 0.55, reps: 8),
            WarmupSetPrescription(weightLb: workingWeightLb * 0.75, reps: 4)
        ]
    }

    private static func isHeavyBarbell(workingWeightLb: Double, displayUnit: WeightDisplayUnit) -> Bool {
        switch displayUnit {
        case .pounds:
            return workingWeightLb > 95
        case .kilograms:
            return WeightStoreConversion.displayValue(storedPounds: workingWeightLb, unit: .kilograms) > 42.5
        }
    }

    private static func isMidBarbell(workingWeightLb: Double, displayUnit: WeightDisplayUnit) -> Bool {
        switch displayUnit {
        case .pounds:
            return workingWeightLb > 65 && workingWeightLb <= 95
        case .kilograms:
            let kg = WeightStoreConversion.displayValue(storedPounds: workingWeightLb, unit: .kilograms)
            let midFloorKg = WeightStoreConversion.displayValue(storedPounds: 65, unit: .kilograms)
            return kg > midFloorKg && kg <= 42.5
        }
    }

    private static func isHeavyAccessoryLoad(workingWeightLb: Double, displayUnit: WeightDisplayUnit) -> Bool {
        switch displayUnit {
        case .pounds:
            return workingWeightLb >= 30
        case .kilograms:
            return WeightStoreConversion.displayValue(storedPounds: workingWeightLb, unit: .kilograms) >= 15
        }
    }

    private static func isLightAccessoryLoad(workingWeightLb: Double, displayUnit: WeightDisplayUnit) -> Bool {
        switch displayUnit {
        case .pounds:
            return workingWeightLb < 15
        case .kilograms:
            let lightFloorKg = WeightStoreConversion.displayValue(storedPounds: 15, unit: .kilograms)
            return WeightStoreConversion.displayValue(storedPounds: workingWeightLb, unit: .kilograms) < lightFloorKg
        }
    }

    private static func emptyBarStoredPounds(displayUnit: WeightDisplayUnit) -> Double {
        switch displayUnit {
        case .pounds:
            return 45
        case .kilograms:
            return WeightStoreConversion.storedPounds(displayValue: 20, unit: .kilograms)
        }
    }

    private static func equipmentFloorStoredPounds(
        equipment: WarmupEquipmentKind,
        displayUnit: WeightDisplayUnit
    ) -> Double {
        switch equipment {
        case .barbell:
            return emptyBarStoredPounds(displayUnit: displayUnit)
        case .dumbbellOrKettlebell:
            switch displayUnit {
            case .pounds: return 5
            case .kilograms: return WeightStoreConversion.storedPounds(displayValue: 2.5, unit: .kilograms)
            }
        case .machineOrCable:
            switch displayUnit {
            case .pounds: return 10
            case .kilograms: return WeightStoreConversion.storedPounds(displayValue: 5, unit: .kilograms)
            }
        case .bodyweight:
            return 0
        }
    }

    // MARK: - Dedup / monotonicity

    private static func sanitize(
        _ raw: [WarmupSetPrescription],
        workingWeightLb: Double,
        floorLb: Double,
        displayUnit: WeightDisplayUnit
    ) -> [WarmupSetPrescription] {
        var rounded: [WarmupSetPrescription] = []
        for set in raw {
            let weight = WeightStoreConversion.roundedStoredPounds(set.weightLb, displayUnit: displayUnit)
            guard weight >= floorLb, weight < workingWeightLb else { continue }
            if let last = rounded.last, abs(last.weightLb - weight) < 0.000_1 {
                continue
            }
            if let last = rounded.last, weight <= last.weightLb {
                continue
            }
            rounded.append(WarmupSetPrescription(weightLb: weight, reps: set.reps))
            if rounded.count == 4 { break }
        }
        return rounded
    }
}

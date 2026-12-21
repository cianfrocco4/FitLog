//
//  EquipmentLoadIncrementResolver.swift
//  FitLog
//
//  Classifies implements via ExerciseEquipmentFilter and snaps loads onto
//  gym-realistic increments. Foundation only — no persistence or UI.
//

import Foundation

enum EquipmentLoadIncrementResolver {

    // MARK: - Classification

    /// Maps an exercise onto a load profile using `ExerciseEquipmentFilter` chips.
    /// Smith / plate-loaded machines are split from selectorized stacks after the
    /// filter has already tagged the row as machine equipment.
    static func profile(for exercise: Exercise) -> LoadEquipmentProfile {
        let chips = ExerciseEquipmentFilter.resolvedChips(for: exercise)
        if chips.contains(.kettlebell) { return .kettlebell }
        if chips.contains(.dumbbell) { return .dumbbell }
        if chips.contains(.barbell) { return .barbell }
        if chips.contains(.cable) { return .cableMachineStack }
        if chips.contains(.machine) {
            return isSmithOrPlateLoaded(exercise) ? .smithPlateLoaded : .cableMachineStack
        }
        if chips.contains(.bodyweight) { return .bodyweightAssisted }
        return .fallback
    }

    /// Builds a stub `Exercise` from a logged name so advisor call sites can classify
    /// without a library lookup.
    static func exerciseForClassification(
        id: UUID?,
        name: String,
        description: String = ""
    ) -> Exercise {
        Exercise(
            id: id ?? UUID(),
            name: name,
            description: description,
            targetedMuscles: []
        )
    }

    // MARK: - Defaults (display units)

    /// Realistic loadable steps matching FitLog logging: plate pairs on bars,
    /// commercial dumbbell racks, selectorized stacks, and kettlebell jumps.
    static func defaultIncrement(
        for profile: LoadEquipmentProfile,
        unit: WeightDisplayUnit
    ) -> Double {
        switch (profile, unit) {
        case (.barbell, .pounds), (.dumbbell, .pounds), (.fallback, .pounds),
             (.bodyweightAssisted, .pounds), (.smithPlateLoaded, .pounds),
             (.kettlebell, .pounds):
            return 5.0
        case (.cableMachineStack, .pounds):
            return 10.0
        case (.barbell, .kilograms), (.dumbbell, .kilograms), (.fallback, .kilograms),
             (.bodyweightAssisted, .kilograms), (.smithPlateLoaded, .kilograms):
            return 2.5
        case (.cableMachineStack, .kilograms):
            return 5.0
        case (.kettlebell, .kilograms):
            return 4.0
        }
    }

    // MARK: - Resolution

    /// Precedence: per-exercise override > per-equipment override > equipment default.
    static func resolvedIncrementDisplay(
        exercise: Exercise,
        unit: WeightDisplayUnit,
        configuration: LoadIncrementConfiguration = .default
    ) -> Double {
        if let exerciseOverride = LoadIncrementValidation.sanitizedIncrement(
            configuration.exerciseOverride(for: exercise.id, unit: unit)
        ) {
            return exerciseOverride
        }
        let profile = profile(for: exercise)
        if let equipmentOverride = LoadIncrementValidation.sanitizedIncrement(
            configuration.equipmentOverride(for: profile, unit: unit)
        ) {
            return equipmentOverride
        }
        return defaultIncrement(for: profile, unit: unit)
    }

    static func resolvedIncrementStoredPounds(
        exercise: Exercise,
        unit: WeightDisplayUnit,
        configuration: LoadIncrementConfiguration = .default
    ) -> Double {
        let display = resolvedIncrementDisplay(
            exercise: exercise,
            unit: unit,
            configuration: configuration
        )
        return WeightStoreConversion.storedPounds(displayValue: display, unit: unit)
    }

    // MARK: - Snapping

    /// Snaps a stored-pound load onto the resolved increment for `exercise`.
    ///
    /// Safety:
    /// - Non-finite inputs become `0`.
    /// - Negative results are clamped to `0`.
    /// - Unweighted bodyweight (`currentWeightLb == 0` and target `<= 0`) stays `0`.
    /// - When `increaseEarned` is true, a positive target never lands `<= currentWeightLb`.
    /// - A positive current load never floors to `0` during a reduction.
    static func snapStoredPounds(
        _ storedPounds: Double,
        exercise: Exercise,
        unit: WeightDisplayUnit,
        configuration: LoadIncrementConfiguration = .default,
        mode: LoadSnapMode = .nearest,
        currentWeightLb: Double? = nil,
        increaseEarned: Bool = false
    ) -> Double {
        let current = sanitizedNonNegative(currentWeightLb ?? 0)
        let target = sanitizedFinite(storedPounds)

        if isUnweightedBodyweight(
            exercise: exercise,
            currentWeightLb: current,
            targetWeightLb: target
        ) {
            return 0
        }

        guard target > 0 else { return 0 }

        let incrementDisplay = resolvedIncrementDisplay(
            exercise: exercise,
            unit: unit,
            configuration: configuration
        )
        guard LoadIncrementValidation.isValidIncrement(incrementDisplay) else {
            return WeightStoreConversion.storedPounds(
                displayValue: WeightStoreConversion.displayValue(storedPounds: target, unit: unit),
                unit: unit
            )
        }

        let displayTarget = WeightStoreConversion.displayValue(storedPounds: target, unit: unit)
        var snappedDisplay = snapDisplay(displayTarget, increment: incrementDisplay, mode: mode)

        let currentDisplay = WeightStoreConversion.displayValue(storedPounds: current, unit: unit)
        if increaseEarned, current > 0 {
            if snappedDisplay <= currentDisplay + 0.000_1 {
                snappedDisplay = nextLoadableStep(
                    above: currentDisplay,
                    increment: incrementDisplay
                )
            }
        } else if snappedDisplay <= 0, current > 0, target > 0 {
            snappedDisplay = lowestPositiveLoad(
                currentDisplay: currentDisplay,
                increment: incrementDisplay
            )
        }

        snappedDisplay = max(0, snappedDisplay)
        guard snappedDisplay.isFinite else { return 0 }
        return WeightStoreConversion.storedPounds(displayValue: snappedDisplay, unit: unit)
    }

    static func snapDisplay(
        _ displayValue: Double,
        increment: Double,
        mode: LoadSnapMode
    ) -> Double {
        guard displayValue.isFinite, LoadIncrementValidation.isValidIncrement(increment) else {
            return 0
        }
        let steps = displayValue / increment
        let snappedSteps: Double
        switch mode {
        case .nearest:
            snappedSteps = steps.rounded()
        case .floor:
            snappedSteps = floor(steps + 1e-9)
        case .ceiling:
            snappedSteps = ceil(steps - 1e-9)
        }
        let snapped = snappedSteps * increment
        guard snapped.isFinite else { return 0 }
        return max(0, snapped)
    }

    /// Smallest positive load that stays on the increment grid and does not exceed `currentDisplay`.
    /// If the current load is already below one increment, keep that logged load.
    static func lowestPositiveLoad(currentDisplay: Double, increment: Double) -> Double {
        guard currentDisplay.isFinite, currentDisplay > 0 else { return 0 }
        guard LoadIncrementValidation.isValidIncrement(increment) else { return currentDisplay }
        if increment <= currentDisplay + 0.000_1 {
            return increment
        }
        return currentDisplay
    }

    /// Next strictly greater loadable step above `currentDisplay`.
    static func nextLoadableStep(above currentDisplay: Double, increment: Double) -> Double {
        guard currentDisplay.isFinite, LoadIncrementValidation.isValidIncrement(increment) else {
            return 0
        }
        let floored = snapDisplay(currentDisplay, increment: increment, mode: .floor)
        let candidate = floored + increment
        if candidate > currentDisplay + 0.000_1 {
            return candidate
        }
        return floored + (2 * increment)
    }

    static func isLoadable(
        storedPounds: Double,
        exercise: Exercise,
        unit: WeightDisplayUnit,
        configuration: LoadIncrementConfiguration = .default
    ) -> Bool {
        guard storedPounds.isFinite, storedPounds >= 0 else { return false }
        if storedPounds == 0 { return true }
        let snapped = snapStoredPounds(
            storedPounds,
            exercise: exercise,
            unit: unit,
            configuration: configuration,
            mode: .nearest
        )
        return abs(snapped - storedPounds) < 0.02
    }

    // MARK: - Private

    private static func isSmithOrPlateLoaded(_ exercise: Exercise) -> Bool {
        let haystack = ExerciseEquipmentFilter.normalize("\(exercise.name) \(exercise.description)")
        let tokens = Set(haystack.split(separator: " ").map(String.init))
        if tokens.contains("smith") { return true }
        if haystack.contains("plate loaded") || tokens.contains("plateloaded") { return true }
        return false
    }

    private static func isUnweightedBodyweight(
        exercise: Exercise,
        currentWeightLb: Double,
        targetWeightLb: Double
    ) -> Bool {
        guard profile(for: exercise) == .bodyweightAssisted else { return false }
        return currentWeightLb <= 0 && targetWeightLb <= 0
    }

    private static func sanitizedFinite(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return value
    }

    private static func sanitizedNonNegative(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return max(0, value)
    }
}

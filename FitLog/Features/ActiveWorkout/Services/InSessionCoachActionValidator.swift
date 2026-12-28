//
//  InSessionCoachActionValidator.swift
//  FitLog
//
//  Catalog and numeric validation for mid-workout Coach actions.
//  Invalid payloads return nil so the chat stays plain text.
//

import Foundation

enum InSessionCoachActionValidator {
    static func validate(
        payload: InSessionCoachActionPayload?,
        catalog: [Exercise],
        context: InSessionCoachLiveContext,
        currentExercise: Exercise?
    ) -> InSessionCoachValidatedAction? {
        guard let payload else { return nil }

        switch payload.kind {
        case .swapExercise:
            return validateSwap(payload, catalog: catalog, context: context)
        case .adjustTarget:
            return validateAdjust(payload, context: context, currentExercise: currentExercise)
        case .addWarmupSets:
            return validateWarmups(payload, context: context, currentExercise: currentExercise)
        }
    }

    static func ingest(
        raw: String,
        catalog: [Exercise],
        context: InSessionCoachLiveContext,
        currentExercise: Exercise?
    ) -> (displayText: String, action: InSessionCoachValidatedAction?) {
        let parsed = InSessionCoachActionParser.parse(raw)
        let action = validate(
            payload: parsed.payload,
            catalog: catalog,
            context: context,
            currentExercise: currentExercise
        )
        let text = parsed.displayText.trimmingCharacters(in: .whitespacesAndNewlines)
        return (text.isEmpty ? InSessionCoachActionParser.stripActionArtifacts(from: raw) : text, action)
    }

    private static func validateSwap(
        _ payload: InSessionCoachActionPayload,
        catalog: [Exercise],
        context: InSessionCoachLiveContext
    ) -> InSessionCoachValidatedAction? {
        guard let resolved = InSessionCoachCatalogResolver.resolve(
            exerciseId: payload.exerciseId,
            exerciseName: payload.exerciseName,
            catalog: catalog
        ) else { return nil }

        if let currentId = context.exerciseId, resolved.id == currentId {
            return nil
        }
        if context.occupiedExerciseIds.contains(resolved.id) {
            return nil
        }

        let remaining = max(0, context.remainingSetCount)
        let reps = payload.targetReps ?? context.currentTargetReps ?? parsedReps(context.recommendedReps) ?? 8
        guard (InSessionCoachBounds.minReps...InSessionCoachBounds.maxReps).contains(reps) else { return nil }

        let summarySets = max(remaining, 1)
        let summary = "Swap to \(resolved.name) · \(summarySets)×\(reps)"
        return InSessionCoachValidatedAction(
            kind: .swapExercise,
            summary: summary,
            swapExercise: resolved,
            remainingSetCount: remaining,
            targetReps: reps
        )
    }

    private static func validateAdjust(
        _ payload: InSessionCoachActionPayload,
        context: InSessionCoachLiveContext,
        currentExercise: Exercise?
    ) -> InSessionCoachValidatedAction? {
        let unit = resolvedUnit(payload.unit, fallback: context.displayUnit)
        var weightLb = context.currentTargetWeightLb
        var reps = context.currentTargetReps ?? parsedReps(context.recommendedReps)

        if let targetWeight = payload.targetWeight {
            guard targetWeight.isFinite else { return nil }
            let stored: Double
            if payload.weightIsStoredPounds {
                stored = targetWeight
            } else {
                stored = WeightStoreConversion.storedPounds(displayValue: targetWeight, unit: unit)
            }
            guard stored >= InSessionCoachBounds.minWeightLb, stored <= InSessionCoachBounds.maxWeightLb else { return nil }
            // Stored-pound targets are already in the persistence unit. Snap them
            // on the pound increment so a kilogram display context cannot rewrite
            // 175 lb into 80 kg and back to 176.37 lb.
            let snapUnit: WeightDisplayUnit = payload.weightIsStoredPounds ? .pounds : context.displayUnit
            weightLb = snap(stored, exercise: currentExercise, unit: snapUnit)
        }
        if let targetReps = payload.targetReps {
            guard (InSessionCoachBounds.minReps...InSessionCoachBounds.maxReps).contains(targetReps) else { return nil }
            reps = targetReps
        }

        guard payload.targetWeight != nil || payload.targetReps != nil else { return nil }
        guard let reps, (InSessionCoachBounds.minReps...InSessionCoachBounds.maxReps).contains(reps) else { return nil }

        let displayWeight = weightLb.map { WeightStoreConversion.displayValue(storedPounds: $0, unit: context.displayUnit) }
        let weightText: String
        if let displayWeight {
            weightText = "\(CoachActionPOSIX.formatDecimal(displayWeight)) \(context.displayUnit.shortLabel)"
        } else {
            weightText = "bodyweight"
        }
        let summary = "Adjust remaining sets to \(weightText) × \(reps)"
        return InSessionCoachValidatedAction(
            kind: .adjustTarget,
            summary: summary,
            remainingSetCount: context.remainingSetCount,
            targetWeightLb: weightLb,
            targetReps: reps
        )
    }

    private static func validateWarmups(
        _ payload: InSessionCoachActionPayload,
        context: InSessionCoachLiveContext,
        currentExercise: Exercise?
    ) -> InSessionCoachValidatedAction? {
        var prescriptions: [WarmupSetPrescription] = []

        if payload.warmupSetsExplicit, payload.warmupSets.isEmpty {
            return nil
        }
        if !payload.warmupSets.isEmpty {
            for set in payload.warmupSets {
                guard set.weight.isFinite, set.reps >= InSessionCoachBounds.minReps, set.reps <= InSessionCoachBounds.maxReps else {
                    return nil
                }
                let unit = resolvedUnit(set.unit ?? payload.unit, fallback: context.displayUnit)
                let stored = WeightStoreConversion.storedPounds(displayValue: set.weight, unit: unit)
                guard stored >= InSessionCoachBounds.minWeightLb, stored <= InSessionCoachBounds.maxWeightLb else { return nil }
                prescriptions.append(
                    WarmupSetPrescription(
                        weightLb: snap(stored, exercise: currentExercise, unit: context.displayUnit),
                        reps: set.reps
                    )
                )
            }
        } else {
            let count = payload.warmupCount ?? 2
            guard (InSessionCoachBounds.minWarmupCount...InSessionCoachBounds.maxWarmupCount).contains(count) else {
                return nil
            }
            prescriptions = generatedWarmups(
                count: count,
                context: context,
                currentExercise: currentExercise
            )
            guard !prescriptions.isEmpty else { return nil }
        }

        guard (InSessionCoachBounds.minWarmupCount...InSessionCoachBounds.maxWarmupCount).contains(prescriptions.count) else {
            return nil
        }

        let labels = prescriptions.map { set -> String in
            let display = WeightStoreConversion.displayValue(storedPounds: set.weightLb, unit: context.displayUnit)
            return "\(CoachActionPOSIX.formatDecimal(display)) \(context.displayUnit.shortLabel)"
        }
        let summary = "Add \(prescriptions.count) warm-up sets · \(labels.joined(separator: ", "))"
        return InSessionCoachValidatedAction(
            kind: .addWarmupSets,
            summary: summary,
            remainingSetCount: context.remainingSetCount,
            warmupSets: prescriptions
        )
    }

    private static func generatedWarmups(
        count: Int,
        context: InSessionCoachLiveContext,
        currentExercise: Exercise?
    ) -> [WarmupSetPrescription] {
        let working = context.currentTargetWeightLb ?? 0
        if let currentExercise, working > 0 {
            let calculated = WarmupSetCalculator.calculate(
                for: currentExercise,
                workingWeightLb: working,
                displayUnit: context.displayUnit,
                workingTargetReps: context.currentTargetReps
            ).sets
            if calculated.count >= count {
                return Array(calculated.prefix(count))
            }
            if !calculated.isEmpty {
                return calculated
            }
        }

        if working <= 0 {
            return (0..<count).map { index in
                WarmupSetPrescription(weightLb: 0, reps: max(8, (context.currentTargetReps ?? 8) + (count - index)))
            }
        }

        let fractions: [Double] = count == 1 ? [0.5] : (0..<count).map { index in
            0.4 + (0.4 * Double(index) / Double(max(count - 1, 1)))
        }
        return fractions.map { fraction in
            let raw = working * fraction
            return WarmupSetPrescription(
                weightLb: snap(raw, exercise: currentExercise, unit: context.displayUnit),
                reps: fraction < 0.7 ? 8 : 5
            )
        }
    }

    static func snap(_ storedPounds: Double, exercise: Exercise?, unit: WeightDisplayUnit) -> Double {
        guard storedPounds.isFinite else { return 0 }
        let clamped = min(max(storedPounds, InSessionCoachBounds.minWeightLb), InSessionCoachBounds.maxWeightLb)
        if let exercise {
            return EquipmentLoadIncrementResolver.snapStoredPounds(
                clamped,
                exercise: exercise,
                unit: unit
            )
        }
        return WeightStoreConversion.roundedStoredPounds(clamped, displayUnit: unit)
    }

    private static func resolvedUnit(_ raw: String?, fallback: WeightDisplayUnit) -> WeightDisplayUnit {
        guard let raw else { return fallback }
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "kg", "kilogram", "kilograms":
            return .kilograms
        case "lb", "lbs", "pound", "pounds":
            return .pounds
        default:
            return fallback
        }
    }

    private static func parsedReps(_ raw: String) -> Int? {
        let digits = raw.split(whereSeparator: { !$0.isNumber })
        guard let first = digits.first, let value = Int(first) else { return nil }
        return value
    }
}

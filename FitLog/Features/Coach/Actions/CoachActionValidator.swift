//
//  CoachActionValidator.swift
//  FitLog
//
//  Safety checks, catalog verification, load-jump limits, and Before → After diffs.
//

import Foundation

enum CoachActionValidator {
    static let startWorkoutReason = "Start a workout to apply"
    static let createProgramReason = "Create an active program to apply"

    static func validate(
        _ proposal: CoachActionProposal,
        context: CoachActionValidationContext
    ) -> CoachActionValidationOutcome {
        if proposal.schemaVersion != CoachActionSchemaVersion.current {
            return reject(
                proposal,
                reason: .unsupportedSchemaVersion,
                message: "schemaVersion must be \(CoachActionSchemaVersion.current)."
            )
        }

        switch proposal.payload {
        case .navigation:
            return .accepted(
                ValidatedCoachActionCard(
                    proposal: proposal,
                    payload: proposal.payload,
                    diff: nil,
                    state: .ready
                )
            )
        case .swapExercise(let payload):
            return validateSwap(proposal, payload: payload, context: context)
        case .editMesocycleDay(let payload):
            return validateMesocycle(proposal, payload: payload, context: context)
        case .applySessionAdjustment(let payload):
            return validateAdjustment(proposal, payload: payload, context: context)
        }
    }

    static func validate(
        _ proposals: [CoachActionProposal],
        context: CoachActionValidationContext
    ) -> (cards: [ValidatedCoachActionCard], rejections: [CoachActionRejection]) {
        var cards: [ValidatedCoachActionCard] = []
        var rejections: [CoachActionRejection] = []
        for proposal in proposals {
            switch validate(proposal, context: context) {
            case .accepted(let card):
                cards.append(card)
            case .rejected(let rejection):
                rejections.append(rejection)
            }
        }
        return (cards, rejections)
    }

    // MARK: - swap_exercise

    private static func validateSwap(
        _ proposal: CoachActionProposal,
        payload: SwapExercisePayload,
        context: CoachActionValidationContext
    ) -> CoachActionValidationOutcome {
        if payload.fromExerciseId == payload.toExerciseId {
            return reject(proposal, reason: .sameExerciseSwap, message: "fromExerciseId and toExerciseId must differ.")
        }
        guard context.exercisesById[payload.fromExerciseId] != nil else {
            return reject(proposal, reason: .unverifiedExercise, message: "fromExerciseId is not in the exercise catalog.")
        }
        guard let toExercise = context.exercisesById[payload.toExerciseId] else {
            return reject(proposal, reason: .unverifiedExercise, message: "toExerciseId is not in the exercise catalog.")
        }

        if let sets = payload.recommendedSets, !(1...10).contains(sets) {
            return reject(proposal, reason: .outOfRange, message: "recommendedSets must be in 1...10.")
        }
        if let reps = payload.recommendedReps {
            let trimmed = reps.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed.count > 16 {
                return reject(proposal, reason: .invalidField, message: "recommendedReps must be 1...16 trimmed characters.")
            }
        }

        if payload.targetScope == .programDay {
            let key = payload.programDayKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if key.isEmpty {
                return reject(proposal, reason: .missingProgramDayKey, message: "programDayKey is required when targetScope is program_day.")
            }
            if !CoachActionPOSIX.isValidISODayKey(key) {
                return reject(proposal, reason: .invalidDayKey, message: "programDayKey must be a real yyyy-MM-dd date.")
            }
        }

        let targetExercises = swapTargetExercises(payload, context: context)
        let fromSnapshot = targetExercises?.first(where: { $0.exerciseId == payload.fromExerciseId })
        if targetExercises != nil, fromSnapshot == nil {
            return reject(
                proposal,
                reason: .exerciseNotInTarget,
                message: "fromExerciseId is not present in the target session or workout."
            )
        }

        let fromName = fromSnapshot?.name
            ?? context.exercisesById[payload.fromExerciseId]?.name
            ?? "Exercise"
        let sets = payload.preservePrescription
            ? (fromSnapshot?.sets ?? payload.recommendedSets ?? 3)
            : (payload.recommendedSets ?? fromSnapshot?.sets ?? 3)
        let reps = payload.preservePrescription
            ? (fromSnapshot?.recommendedReps ?? payload.recommendedReps ?? "8-12")
            : (trimmedNonEmpty(payload.recommendedReps) ?? fromSnapshot?.recommendedReps ?? "8-12")

        let before = "\(fromName) (\(sets) × \(fromSnapshot?.recommendedReps ?? reps))"
        let after = "\(toExercise.name) (\(sets) × \(reps))"
        let pill = "\(fromName) → \(toExercise.name) (\(sets) × \(reps))"
        let diff = CoachActionDiff(beforeSummary: before, afterSummary: after, compactPill: pill)

        var sanitized = payload
        sanitized.recommendedReps = trimmedNonEmpty(payload.recommendedReps)
        sanitized.programDayKey = trimmedNonEmpty(payload.programDayKey)
        sanitized.applyToTemplate = payload.applyToTemplate

        return .accepted(
            ValidatedCoachActionCard(
                proposal: proposal,
                payload: .swapExercise(sanitized),
                diff: diff,
                state: swapReadiness(payload, context: context)
            )
        )
    }

    private static func swapTargetExercises(
        _ payload: SwapExercisePayload,
        context: CoachActionValidationContext
    ) -> [CoachActionExerciseSnapshot]? {
        switch payload.targetScope {
        case .activeSession:
            return context.activeSessionExercises
        case .todayWorkout:
            return context.todayWorkoutExercises ?? context.activeSessionExercises
        case .programDay:
            guard let key = payload.programDayKey else { return context.mesocycleDays == nil ? nil : [] }
            if let exercises = context.programDayExercisesByKey[key] {
                return exercises
            }
            if let day = context.mesocycleDays?.first(where: { $0.dayKey == key }) {
                return day.exercises
            }
            return context.hasActiveProgram ? [] : nil
        }
    }

    private static func swapReadiness(
        _ payload: SwapExercisePayload,
        context: CoachActionValidationContext
    ) -> CoachActionCardState {
        switch payload.targetScope {
        case .activeSession:
            return context.hasActiveSession ? .ready : .disabled(reason: startWorkoutReason)
        case .todayWorkout:
            return context.hasTodayWorkout ? .ready : .disabled(reason: startWorkoutReason)
        case .programDay:
            return context.hasActiveProgram ? .ready : .disabled(reason: createProgramReason)
        }
    }

    // MARK: - edit_mesocycle_day

    private static func validateMesocycle(
        _ proposal: CoachActionProposal,
        payload: EditMesocycleDayPayload,
        context: CoachActionValidationContext
    ) -> CoachActionValidationOutcome {
        let dayKey = trimmedNonEmpty(payload.dayKey)
        if payload.dayKey != nil, dayKey == nil {
            return reject(proposal, reason: .invalidDayKey, message: "dayKey must be a non-empty ISO date.")
        }
        if let dayKey, !CoachActionPOSIX.isValidISODayKey(dayKey) {
            return reject(proposal, reason: .invalidDayKey, message: "dayKey must be a real yyyy-MM-dd date.")
        }
        if payload.dayIndex == nil && dayKey == nil {
            return reject(proposal, reason: .missingDayIdentifier, message: "dayKey and/or dayIndex is required.")
        }
        if let dayIndex = payload.dayIndex, !(0...6).contains(dayIndex) {
            return reject(proposal, reason: .outOfRange, message: "dayIndex must be in 0...6.")
        }

        switch payload.operation {
        case .renameFocus:
            let label = trimmedNonEmpty(payload.newFocusLabel) ?? ""
            if label.isEmpty || label.count > 48 {
                return reject(proposal, reason: .missingRequiredField, message: "newFocusLabel is required for rename_focus (max 48 characters).")
            }
        case .setRestDay:
            break
        case .adjustVolume:
            if let delta = payload.setDelta, !(-3...2).contains(delta) {
                return reject(proposal, reason: .outOfRange, message: "setDelta must be in -3...2.")
            }
            if payload.setDelta == nil {
                guard let multiplier = payload.volumeMultiplier else {
                    return reject(proposal, reason: .missingRequiredField, message: "volumeMultiplier is required for adjust_volume when setDelta is omitted.")
                }
                if !multiplier.isFinite || multiplier < 0.5 || multiplier > 1.25 {
                    return reject(proposal, reason: .outOfRange, message: "volumeMultiplier must be a finite value in 0.5...1.25.")
                }
            } else if let multiplier = payload.volumeMultiplier {
                if !multiplier.isFinite || multiplier < 0.5 || multiplier > 1.25 {
                    return reject(proposal, reason: .outOfRange, message: "volumeMultiplier must be a finite value in 0.5...1.25.")
                }
            }
        case .swapDays:
            guard let dayIndex = payload.dayIndex else {
                return reject(proposal, reason: .missingRequiredField, message: "dayIndex is required for swap_days.")
            }
            guard let swapWith = payload.swapWithDayIndex else {
                return reject(proposal, reason: .missingRequiredField, message: "swapWithDayIndex is required for swap_days.")
            }
            if !(0...6).contains(swapWith) {
                return reject(proposal, reason: .outOfRange, message: "swapWithDayIndex must be in 0...6.")
            }
            if swapWith == dayIndex {
                return reject(proposal, reason: .invalidField, message: "swapWithDayIndex must differ from dayIndex.")
            }
            if context.hasActiveProgram,
               context.mesocycleDays?.contains(where: { $0.dayIndex == swapWith }) != true {
                return reject(proposal, reason: .invalidField, message: "swapWithDayIndex does not match an active mesocycle day.")
            }
        }

        let resolved = resolveDay(payload, context: context)
        if dayKey != nil, let dayIndex = payload.dayIndex, let resolved, resolved.dayIndex != dayIndex {
            return reject(proposal, reason: .invalidField, message: "dayKey does not match dayIndex.")
        }
        if dayKey != nil || payload.dayIndex != nil, context.hasActiveProgram, resolved == nil {
            return reject(proposal, reason: .invalidField, message: "No mesocycle day matches the requested dayKey/dayIndex.")
        }

        var sanitized = payload
        sanitized.dayKey = dayKey
        sanitized.newFocusLabel = trimmedNonEmpty(payload.newFocusLabel)
        sanitized.applyToTemplate = payload.applyToTemplate

        let diff = mesocycleDiff(payload: sanitized, day: resolved)
        let state: CoachActionCardState = context.hasActiveProgram
            ? .ready
            : .disabled(reason: createProgramReason)

        return .accepted(
            ValidatedCoachActionCard(
                proposal: proposal,
                payload: .editMesocycleDay(sanitized),
                diff: diff,
                state: state
            )
        )
    }

    private static func resolveDay(
        _ payload: EditMesocycleDayPayload,
        context: CoachActionValidationContext
    ) -> CoachActionMesocycleDaySnapshot? {
        guard let days = context.mesocycleDays else { return nil }
        if let key = trimmedNonEmpty(payload.dayKey),
           let match = days.first(where: { $0.dayKey == key }) {
            return match
        }
        if let index = payload.dayIndex {
            return days.first(where: { $0.dayIndex == index })
        }
        return nil
    }

    private static func mesocycleDiff(
        payload: EditMesocycleDayPayload,
        day: CoachActionMesocycleDaySnapshot?
    ) -> CoachActionDiff {
        let dayName = day?.dayName ?? weekdayName(payload.dayIndex)
        let beforeFocus = day?.isRestDay == true ? "Rest Day" : (day?.focusLabel ?? "Training")
        let before = "\(dayName): \(beforeFocus)"

        let afterFocus: String
        switch payload.operation {
        case .renameFocus:
            afterFocus = payload.newFocusLabel ?? beforeFocus
        case .setRestDay:
            afterFocus = "Rest Day"
        case .adjustVolume:
            if let delta = payload.setDelta {
                afterFocus = "\(beforeFocus) (\(delta >= 0 ? "+" : "")\(delta) sets)"
            } else if let multiplier = payload.volumeMultiplier {
                afterFocus = "\(beforeFocus) (×\(CoachActionPOSIX.formatDecimal(multiplier)))"
            } else {
                afterFocus = beforeFocus
            }
        case .swapDays:
            afterFocus = "Swap with day \(payload.swapWithDayIndex ?? 0)"
        }

        let after = "\(dayName): \(afterFocus)"
        return CoachActionDiff(
            beforeSummary: before,
            afterSummary: after,
            compactPill: "\(before) → \(afterFocus)"
        )
    }

    private static func weekdayName(_ dayIndex: Int?) -> String {
        let names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        guard let dayIndex, names.indices.contains(dayIndex) else { return "Day" }
        return names[dayIndex]
    }

    // MARK: - apply_session_adjustment

    private static func validateAdjustment(
        _ proposal: CoachActionProposal,
        payload: ApplySessionAdjustmentPayload,
        context: CoachActionValidationContext
    ) -> CoachActionValidationOutcome {
        guard context.exercisesById[payload.exerciseId] != nil else {
            return reject(proposal, reason: .unverifiedExercise, message: "exerciseId is not in the exercise catalog.")
        }

        let reason = payload.reason.trimmingCharacters(in: .whitespacesAndNewlines)
        if reason.isEmpty || reason.contains(where: \.isNewline) {
            return reject(proposal, reason: .invalidField, message: "reason must be a trimmed non-empty single line.")
        }

        if payload.targetWeightLb == nil && payload.targetReps == nil && payload.targetSets == nil && payload.targetRPE == nil {
            return reject(proposal, reason: .missingRequiredField, message: "At least one of targetWeightLb, targetReps, targetSets, or targetRPE is required.")
        }

        if let sets = payload.targetSets, !(1...10).contains(sets) {
            return reject(proposal, reason: .outOfRange, message: "targetSets must be in 1...10.")
        }
        if let reps = payload.targetReps, !(1...50).contains(reps) {
            return reject(proposal, reason: .outOfRange, message: "targetReps must be in 1...50.")
        }
        if let rpe = payload.targetRPE {
            if !rpe.isFinite || rpe < 5.0 || rpe > 10.0 {
                return reject(proposal, reason: .outOfRange, message: "targetRPE must be a finite value in 5.0...10.0.")
            }
        }

        var sanitized = payload
        sanitized.reason = reason
        sanitized.applyToTemplate = payload.applyToTemplate

        if let weight = payload.targetWeightLb {
            if !weight.isFinite || weight <= 0 {
                return reject(proposal, reason: .unsafeLoadJump, message: "targetWeightLb must be a finite value greater than 0.")
            }
            if weight > 1500 {
                return reject(proposal, reason: .unsafeLoadJump, message: "targetWeightLb cannot exceed 1500 lb.")
            }
            let rounded = WeightStoreConversion.roundedStoredPounds(weight, displayUnit: context.displayUnit)
            if !rounded.isFinite || rounded <= 0 {
                return reject(proposal, reason: .unsafeLoadJump, message: "targetWeightLb rounded to a non-positive load.")
            }
            if rounded > 1500 {
                return reject(proposal, reason: .unsafeLoadJump, message: "targetWeightLb cannot exceed 1500 lb.")
            }
            sanitized.targetWeightLb = rounded

            if let current = currentWorkingWeight(exerciseId: payload.exerciseId, context: context), current > 0 {
                if let jump = loadJumpRejection(current: current, proposed: rounded) {
                    return reject(proposal, reason: .unsafeLoadJump, message: jump)
                }
            }
        }

        let snapshot = context.activeSessionExercises?.first(where: { $0.exerciseId == payload.exerciseId })
            ?? context.todayWorkoutExercises?.first(where: { $0.exerciseId == payload.exerciseId })
        if context.hasActiveSession, snapshot == nil {
            return reject(
                proposal,
                reason: .exerciseNotInTarget,
                message: "exerciseId is not present in the active session."
            )
        }

        let diff = adjustmentDiff(
            payload: sanitized,
            snapshot: snapshot,
            exerciseName: context.exercisesById[payload.exerciseId]?.name ?? "Exercise",
            unit: context.displayUnit
        )
        let state: CoachActionCardState = context.hasActiveSession
            ? .ready
            : .disabled(reason: startWorkoutReason)

        return .accepted(
            ValidatedCoachActionCard(
                proposal: proposal,
                payload: .applySessionAdjustment(sanitized),
                diff: diff,
                state: state
            )
        )
    }

    private static func currentWorkingWeight(
        exerciseId: UUID,
        context: CoachActionValidationContext
    ) -> Double? {
        let snapshot = context.activeSessionExercises?.first(where: { $0.exerciseId == exerciseId })
            ?? context.todayWorkoutExercises?.first(where: { $0.exerciseId == exerciseId })
        return snapshot?.workingWeightLb
    }

    /// When current working weight > 0, reject increases > 25% or > 50 lb, and decreases > 40%.
    static func loadJumpRejection(current: Double, proposed: Double) -> String? {
        guard current > 0, current.isFinite, proposed.isFinite else { return nil }
        let delta = proposed - current
        if delta > 0 {
            let percent = delta / current
            if percent > 0.25 || delta > 50 {
                return "Load increase exceeds the safe single-session limit (25% or 50 lb)."
            }
        } else if delta < 0 {
            let percentDrop = (-delta) / current
            if percentDrop > 0.40 {
                return "Load decrease exceeds the safe single-session limit (40%)."
            }
        }
        return nil
    }

    private static func adjustmentDiff(
        payload: ApplySessionAdjustmentPayload,
        snapshot: CoachActionExerciseSnapshot?,
        exerciseName: String,
        unit: WeightDisplayUnit
    ) -> CoachActionDiff {
        let beforeWeight = snapshot?.workingWeightLb
        let beforeReps = snapshot?.reps ?? snapshot.flatMap { Int($0.recommendedReps) } ?? payload.targetReps
        let beforeSets = snapshot?.sets ?? payload.targetSets ?? 3

        let afterWeight = payload.targetWeightLb ?? beforeWeight
        let afterReps = payload.targetReps ?? beforeReps
        let afterSets = payload.targetSets ?? beforeSets

        let before = formatLoadLine(weightLb: beforeWeight, reps: beforeReps, sets: beforeSets, unit: unit, fallbackName: exerciseName)
        let after = formatLoadLine(weightLb: afterWeight, reps: afterReps, sets: afterSets, unit: unit, fallbackName: exerciseName)
        return CoachActionDiff(
            beforeSummary: before,
            afterSummary: after,
            compactPill: "\(before) → \(after)"
        )
    }

    private static func formatLoadLine(
        weightLb: Double?,
        reps: Int?,
        sets: Int,
        unit: WeightDisplayUnit,
        fallbackName: String
    ) -> String {
        let setsLabel = sets == 1 ? "1 set" : "\(sets) sets"
        if let weightLb, let reps {
            return "\(CoachActionPOSIX.formatWeight(storedPounds: weightLb, unit: unit)) × \(reps) (\(setsLabel))"
        }
        if let weightLb {
            return "\(CoachActionPOSIX.formatWeight(storedPounds: weightLb, unit: unit)) (\(setsLabel))"
        }
        if let reps {
            return "\(fallbackName) × \(reps) (\(setsLabel))"
        }
        return "\(fallbackName) (\(setsLabel))"
    }

    // MARK: - Helpers

    private static func trimmedNonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func reject(
        _ proposal: CoachActionProposal,
        reason: CoachActionRejectionReason,
        message: String
    ) -> CoachActionValidationOutcome {
        .rejected(
            CoachActionRejection(
                kind: proposal.payload.kindRawValue,
                reason: reason,
                message: message
            )
        )
    }
}

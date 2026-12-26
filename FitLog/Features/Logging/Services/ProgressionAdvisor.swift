//
//  ProgressionAdvisor.swift
//  FitLog
//
//  Heuristic progression suggestions for the inline quick-log row.
//  Rules: linear load increment for compounds, double-progression for accessories,
//  deload nudge after 2+ missed sessions in a row.
//

import Foundation

// MARK: - Output

/// Inline logging target suggestion (distinct from WorkoutPlanView's ProgressionSuggestion).
struct InlineProgressionTarget: Equatable {
    let weight: Double          // stored lb
    let reps: Int
    let rpe: Double?
    let hint: String            // Short human-readable explanation chip
    /// True when the chip nudges a cautious PR attempt (strength block, final week).
    var suggestsPRAttempt: Bool = false
}

// MARK: - Advisor

enum ProgressionAdvisor {

    // MARK: Public

    /// Derive a target for the next set from the exercise's recent history.
    ///
    /// - Parameters:
    ///   - exerciseLog: The in-progress log (used to respect current session reps already logged).
    ///   - lastWorkingSets: Working sets from the *previous* session for this exercise (most-recent first).
    ///   - exerciseRole: Compound vs accessory changes the increment strategy.
    ///   - consecutiveMissed: Number of consecutive scheduled sessions skipped before today.
    ///   - blockContext: When set (dynamic program), scales targets with block volume and deload flags.
    ///   - daysSinceLastPerformed: Calendar days since this exercise was last trained. `nil` keeps prior linear / double-progression behavior.
    ///   - limitationMatch: Saved training limitation match. Defaults to `.none` so existing call sites stay unchanged.
    ///   - displayUnit: Active logging unit. Defaults to pounds so existing call sites stay unchanged.
    ///   - incrementConfiguration: Pure override snapshot. Defaults to equipment defaults.
    ///   - exercise: Optional library exercise for equipment classification. When nil, the log name is used.
    ///   - consistencyLockActive: When true, consecutive-miss deloads and calendar comeback ramps are suppressed for the live pause.
    ///   - shortPlannedBreak: When true, a covered short pause does not trigger consecutive-miss deloads.
    static func suggest(
        for exerciseLog: ExerciseLog,
        lastWorkingSets: [LoggedSet],
        exerciseRole: ExerciseRole = .accessory,
        consecutiveMissed: Int = 0,
        blockContext: BlockContext? = nil,
        daysSinceLastPerformed: Int? = nil,
        limitationMatch: LimitationMatch = .none,
        displayUnit: WeightDisplayUnit = .pounds,
        incrementConfiguration: LoadIncrementConfiguration = .default,
        exercise: Exercise? = nil,
        consistencyLockActive: Bool = false,
        shortPlannedBreak: Bool = false
    ) -> InlineProgressionTarget? {
        if case .avoid = limitationMatch {
            return nil
        }

        let lastWorking = lastWorkingSets.filter { $0.countsTowardLoadPRMetrics }
        guard !lastWorking.isEmpty else { return nil }

        let lastWeight = lastWorking.first?.weight ?? 0
        let lastReps   = lastWorking.first?.reps ?? 0
        guard lastWeight > 0 else { return nil }

        let classified = exercise ?? classificationExercise(from: exerciseLog)
        let incrementLb = EquipmentLoadIncrementResolver.resolvedIncrementStoredPounds(
            exercise: classified,
            unit: displayUnit,
            configuration: incrementConfiguration
        )
        let incrementDisplay = EquipmentLoadIncrementResolver.resolvedIncrementDisplay(
            exercise: classified,
            unit: displayUnit,
            configuration: incrementConfiguration
        )

        let protectedMisses = (consistencyLockActive || shortPlannedBreak) ? 0 : consecutiveMissed
        let unrestricted = unrestrictedSuggestion(
            for: exerciseLog,
            lastWorking: lastWorking,
            lastWeight: lastWeight,
            lastReps: lastReps,
            exerciseRole: exerciseRole,
            consecutiveMissed: protectedMisses,
            blockContext: blockContext,
            daysSinceLastPerformed: daysSinceLastPerformed,
            exercise: classified,
            displayUnit: displayUnit,
            incrementConfiguration: incrementConfiguration,
            incrementLb: incrementLb,
            incrementDisplay: incrementDisplay,
            consistencyLockActive: consistencyLockActive
        )
        let capped = applyLimitationCap(
            unrestricted,
            match: limitationMatch,
            lastWeight: lastWeight,
            lastReps: lastReps
        )
        return reroundSuggestion(
            capped,
            exercise: classified,
            displayUnit: displayUnit,
            incrementConfiguration: incrementConfiguration,
            lastWeight: lastWeight,
            limitationMatch: limitationMatch
        )
    }

    private static func unrestrictedSuggestion(
        for exerciseLog: ExerciseLog,
        lastWorking: [LoggedSet],
        lastWeight: Double,
        lastReps: Int,
        exerciseRole: ExerciseRole,
        consecutiveMissed: Int,
        blockContext: BlockContext?,
        daysSinceLastPerformed: Int?,
        exercise: Exercise,
        displayUnit: WeightDisplayUnit,
        incrementConfiguration: LoadIncrementConfiguration,
        incrementLb: Double,
        incrementDisplay: Double,
        consistencyLockActive: Bool
    ) -> InlineProgressionTarget? {

        // Deload after ≥2 missed sessions
        if consecutiveMissed >= 2 {
            let deloadWeight = snap(
                lastWeight * 0.9,
                exercise: exercise,
                displayUnit: displayUnit,
                configuration: incrementConfiguration,
                mode: .floor,
                currentWeightLb: lastWeight
            )
            return applyBlockPolicy(
                InlineProgressionTarget(
                    weight: deloadWeight,
                    reps: lastReps,
                    rpe: 7,
                    hint: "Deload – missed \(consecutiveMissed) sessions",
                    suggestsPRAttempt: false
                ),
                blockContext: blockContext,
                lastBaselineWeight: lastWeight,
                exercise: exercise,
                displayUnit: displayUnit,
                incrementConfiguration: incrementConfiguration
            )
        }

        // Assisted / negative net-load stays on the existing path (already returned above).
        // An active Consistency Lock covers planned breaks, including those longer than 14 days.
        if !consistencyLockActive, let days = daysSinceLastPerformed, days >= 14 {
            let longBreak = days >= 28
            let multiplier = longBreak ? 0.85 : 0.90
            let comebackWeight = conservativeComebackWeight(
                lastWeight: lastWeight,
                multiplier: multiplier,
                exercise: exercise,
                displayUnit: displayUnit,
                incrementConfiguration: incrementConfiguration
            )
            return InlineProgressionTarget(
                weight: comebackWeight,
                reps: lastReps,
                rpe: longBreak ? 6.5 : 7.0,
                hint: "Comeback — returning after \(days)-day break",
                suggestsPRAttempt: false
            )
        }

        switch exerciseRole {
        case .compound:
            let band = compoundRepBand(for: blockContext?.focus.kind)
            let clampedReps = min(max(lastReps, band.lowerBound), band.upperBound)
            let prAttempt = shouldSuggestPRAttempt(blockContext: blockContext)
            let baseLinear = snap(
                lastWeight + incrementLb,
                exercise: exercise,
                displayUnit: displayUnit,
                configuration: incrementConfiguration,
                mode: .nearest,
                currentWeightLb: lastWeight,
                increaseEarned: true
            )
            let suggestedWeight = prAttempt
                ? snap(
                    baseLinear + incrementLb,
                    exercise: exercise,
                    displayUnit: displayUnit,
                    configuration: incrementConfiguration,
                    mode: .nearest,
                    currentWeightLb: lastWeight,
                    increaseEarned: true
                )
                : baseLinear
            let unitLabel = displayUnit.shortLabel
            let incrementLabel = WeightStoreConversion.formatPlateDisplay(incrementDisplay)
            let hintBase = prAttempt
                ? "PR week — top set attempt (+\(WeightStoreConversion.formatPlateDisplay(incrementDisplay * 2)) \(unitLabel) vs last)"
                : "Linear +\(incrementLabel) \(unitLabel)"
            return applyBlockPolicy(
                InlineProgressionTarget(
                    weight: suggestedWeight,
                    reps: clampedReps,
                    rpe: prAttempt ? 9 : 8,
                    hint: hintBase,
                    suggestsPRAttempt: prAttempt
                ),
                blockContext: blockContext,
                lastBaselineWeight: lastWeight,
                exercise: exercise,
                displayUnit: displayUnit,
                incrementConfiguration: incrementConfiguration
            )

        default:
            // Double-progression: push reps to the top of the target range first,
            // then bump weight and reset to bottom of the range.
            let repsRange = adjustedAccessoryRepRange(
                base: exerciseLog.recommendedRepsRange(),
                focusKind: blockContext?.focus.kind
            )
            let targetRepsTop = repsRange.upperBound
            let targetRepsBottom = repsRange.lowerBound

            // If all last sets hit or exceeded the rep ceiling, add weight
            let allHitCeiling = lastWorking.allSatisfy { $0.reps >= targetRepsTop }
            if allHitCeiling {
                let suggestedWeight = snap(
                    lastWeight + incrementLb,
                    exercise: exercise,
                    displayUnit: displayUnit,
                    configuration: incrementConfiguration,
                    mode: .nearest,
                    currentWeightLb: lastWeight,
                    increaseEarned: true
                )
                let incrementLabel = WeightStoreConversion.formatPlateDisplay(incrementDisplay)
                return applyBlockPolicy(
                    InlineProgressionTarget(
                        weight: suggestedWeight,
                        reps: targetRepsBottom,
                        rpe: 8,
                        hint: "Rep ceiling hit — +\(incrementLabel) \(displayUnit.shortLabel), drop reps",
                        suggestsPRAttempt: false
                    ),
                    blockContext: blockContext,
                    lastBaselineWeight: lastWeight,
                    exercise: exercise,
                    displayUnit: displayUnit,
                    incrementConfiguration: incrementConfiguration
                )
            } else {
                // Same weight, push for +1 rep
                return applyBlockPolicy(
                    InlineProgressionTarget(
                        weight: snap(
                            lastWeight,
                            exercise: exercise,
                            displayUnit: displayUnit,
                            configuration: incrementConfiguration,
                            mode: .nearest,
                            currentWeightLb: lastWeight
                        ),
                        reps: min(lastReps + 1, targetRepsTop),
                        rpe: 8,
                        hint: "Double progression — +1 rep",
                        suggestsPRAttempt: false
                    ),
                    blockContext: blockContext,
                    lastBaselineWeight: lastWeight,
                    exercise: exercise,
                    displayUnit: displayUnit,
                    incrementConfiguration: incrementConfiguration
                )
            }
        }
    }

    private static func applyLimitationCap(
        _ suggestion: InlineProgressionTarget?,
        match: LimitationMatch,
        lastWeight: Double,
        lastReps: Int
    ) -> InlineProgressionTarget? {
        guard case .modifyCapLoad = match else { return suggestion }
        if let suggestion, suggestion.weight + 0.000_1 < lastWeight {
            return InlineProgressionTarget(
                weight: suggestion.weight,
                reps: suggestion.reps,
                rpe: min(suggestion.rpe ?? 7.0, 7.0),
                hint: suggestion.hint,
                suggestsPRAttempt: false
            )
        }
        return InlineProgressionTarget(
            weight: lastWeight,
            reps: lastReps,
            rpe: 7.0,
            hint: "Modify / cap load — hold last load",
            suggestsPRAttempt: false
        )
    }

    private static func applyBlockPolicy(
        _ target: InlineProgressionTarget,
        blockContext: BlockContext?,
        lastBaselineWeight: Double,
        exercise: Exercise,
        displayUnit: WeightDisplayUnit,
        incrementConfiguration: LoadIncrementConfiguration
    ) -> InlineProgressionTarget {
        guard let ctx = blockContext else { return target }
        let vol = max(0.45, min(1.25, ctx.volumeMultiplier))
        var weight = snap(
            target.weight * vol,
            exercise: exercise,
            displayUnit: displayUnit,
            configuration: incrementConfiguration,
            mode: .nearest,
            currentWeightLb: lastBaselineWeight
        )
        if ctx.isDeloadBlock {
            weight = min(
                weight,
                snap(
                    lastBaselineWeight * 0.92,
                    exercise: exercise,
                    displayUnit: displayUnit,
                    configuration: incrementConfiguration,
                    mode: .floor,
                    currentWeightLb: lastBaselineWeight
                )
            )
        }
        let tag = ctx.isDeloadBlock ? " · Deload block" : " · \(ctx.focus.displayTitle)"
        return InlineProgressionTarget(
            weight: max(0, weight),
            reps: target.reps,
            rpe: target.rpe,
            hint: target.hint + tag,
            suggestsPRAttempt: target.suggestsPRAttempt
        )
    }

    private static func compoundRepBand(for focusKind: BlockFocusKind?) -> ClosedRange<Int> {
        switch focusKind {
        case .strength: return 3 ... 6
        case .power: return 2 ... 5
        case .endurance, .hybrid: return 10 ... 18
        case .deload: return 6 ... 10
        case .hypertrophy, .general, .none: return 5 ... 10
        }
    }

    private static func adjustedAccessoryRepRange(base: ClosedRange<Int>, focusKind: BlockFocusKind?) -> ClosedRange<Int> {
        guard let k = focusKind else { return base }
        switch k {
        case .strength:
            return max(base.lowerBound, 3) ... min(max(base.upperBound, 5), 8)
        case .hypertrophy, .general:
            return max(base.lowerBound, 6) ... max(base.upperBound, 12)
        case .endurance, .hybrid:
            return max(base.lowerBound, 12) ... max(base.upperBound, 22)
        case .power:
            return max(base.lowerBound, 2) ... min(max(base.upperBound, 6), 8)
        case .deload:
            return max(6, base.lowerBound) ... min(15, base.upperBound)
        }
    }

    /// Floor onto the resolved increment so a comeback target never exceeds `lastWeight * multiplier`.
    private static func conservativeComebackWeight(
        lastWeight: Double,
        multiplier: Double,
        exercise: Exercise,
        displayUnit: WeightDisplayUnit,
        incrementConfiguration: LoadIncrementConfiguration
    ) -> Double {
        let raw = lastWeight * multiplier
        let floored = snap(
            raw,
            exercise: exercise,
            displayUnit: displayUnit,
            configuration: incrementConfiguration,
            mode: .floor,
            currentWeightLb: lastWeight
        )
        return min(lastWeight, max(0, floored))
    }

    private static func classificationExercise(from exerciseLog: ExerciseLog) -> Exercise {
        let name = exerciseLog.workoutExercise.snapshot?.nameAtTimeOfLog
            ?? exerciseLog.workoutExercise.slotLabel
        return EquipmentLoadIncrementResolver.exerciseForClassification(
            id: exerciseLog.workoutExercise.exerciseId,
            name: name
        )
    }

    private static func snap(
        _ storedPounds: Double,
        exercise: Exercise,
        displayUnit: WeightDisplayUnit,
        configuration: LoadIncrementConfiguration,
        mode: LoadSnapMode,
        currentWeightLb: Double,
        increaseEarned: Bool = false
    ) -> Double {
        EquipmentLoadIncrementResolver.snapStoredPounds(
            storedPounds,
            exercise: exercise,
            unit: displayUnit,
            configuration: configuration,
            mode: mode,
            currentWeightLb: currentWeightLb,
            increaseEarned: increaseEarned
        )
    }

    private static func reroundSuggestion(
        _ suggestion: InlineProgressionTarget?,
        exercise: Exercise,
        displayUnit: WeightDisplayUnit,
        incrementConfiguration: LoadIncrementConfiguration,
        lastWeight: Double,
        limitationMatch: LimitationMatch
    ) -> InlineProgressionTarget? {
        guard let suggestion else { return nil }
        if abs(suggestion.weight - lastWeight) < 0.000_1 {
            return suggestion
        }
        let increaseEarned: Bool
        if case .modifyCapLoad = limitationMatch {
            increaseEarned = false
        } else {
            increaseEarned = suggestion.weight > lastWeight + 0.000_1
        }
        let snapped = snap(
            suggestion.weight,
            exercise: exercise,
            displayUnit: displayUnit,
            configuration: incrementConfiguration,
            mode: increaseEarned ? .nearest : .floor,
            currentWeightLb: lastWeight,
            increaseEarned: increaseEarned
        )
        return InlineProgressionTarget(
            weight: snapped,
            reps: suggestion.reps,
            rpe: suggestion.rpe,
            hint: suggestion.hint,
            suggestsPRAttempt: suggestion.suggestsPRAttempt
        )
    }

    private static func shouldSuggestPRAttempt(blockContext: BlockContext?) -> Bool {
        guard let ctx = blockContext else { return false }
        guard ctx.focus.kind == .strength, !ctx.isDeloadBlock else { return false }
        let lastWeekIndex = max(0, ctx.blockDurationWeeks - 1)
        return ctx.weekIndexInBlock == lastWeekIndex
    }

    // MARK: - History helpers

    /// Extracts the last N working sets for a given exercise from completed sessions (most-recent first).
    static func lastWorkingSets(
        forExerciseId id: UUID,
        from completedSessions: [WorkoutSession],
        limit: Int = 5,
        skipRecords: [ExerciseSkipRecord] = ExerciseSkipReasonLookup.records()
    ) -> [LoggedSet] {
        completedSessions
            .filter { $0.isCompleted }
            .sorted { ($0.endTime ?? $0.startTime) > ($1.endTime ?? $1.startTime) }
            .filter { session in
                !ExerciseSkipProgressionFilter.excludesFromProgression(
                    sessionID: session.id,
                    exerciseID: id,
                    records: skipRecords
                )
            }
            .flatMap { $0.exerciseLogs.filter { $0.workoutExercise.exerciseId == id } }
            .flatMap { $0.loggedSets }
            .filter { $0.countsTowardLoadPRMetrics }
            .prefix(limit)
            .map { $0 }
    }
}

// MARK: - Helpers

private extension ExerciseLog {
    func recommendedRepsRange() -> ClosedRange<Int> {
        let raw = workoutExercise.recommendedReps  // e.g. "8-12"
        let parts = raw.split(separator: "-").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        if parts.count == 2 { return parts[0]...parts[1] }
        if let single = parts.first { return single...single }
        return 8...12
    }
}

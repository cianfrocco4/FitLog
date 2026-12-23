//
//  ComebackSuggestionPresentation.swift
//  FitLog
//
//  Maps AdaptiveOverloadEngine comeback / deload state onto sibling logger
//  surfaces (suggested-target chip, Beat previous, performance chart).
//

import Foundation

enum ComebackSuggestionPresentation {
    /// Hide "Beat previous" when a comeback ramp or scheduled deload is active.
    static func showsBeatPrevious(
        comebackTier: AdaptiveOverloadEngine.ComebackTier,
        isScheduledDeload: Bool,
        hasIncreaseSuggestion: Bool,
        limitationMatch: LimitationMatch = .none
    ) -> Bool {
        guard hasIncreaseSuggestion else { return false }
        if isScheduledDeload { return false }
        if comebackTier != .none { return false }
        if LimitationActiveLookup.isConstrained(limitationMatch) { return false }
        return true
    }

    /// Chip "Last" weight. Comeback / deload reductions are based on the top
    /// working set, so the label must use that same baseline.
    static func chipLastWeightLb(
        displayedFirstSetWeightLb: Double?,
        topWorkingWeightLb: Double?,
        comebackTier: AdaptiveOverloadEngine.ComebackTier,
        isScheduledDeload: Bool,
        limitationMatch: LimitationMatch = .none
    ) -> Double? {
        if comebackTier != .none || isScheduledDeload || LimitationActiveLookup.isConstrained(limitationMatch) {
            return topWorkingWeightLb ?? displayedFirstSetWeightLb
        }
        return displayedFirstSetWeightLb
    }

    /// Chip "Last" reps. Pair with `chipLastWeightLb` so the label is a set that was logged.
    static func chipLastReps(
        displayedFirstSetReps: Int?,
        topSetReps: Int?,
        comebackTier: AdaptiveOverloadEngine.ComebackTier,
        isScheduledDeload: Bool,
        limitationMatch: LimitationMatch = .none
    ) -> Int? {
        if comebackTier != .none || isScheduledDeload || LimitationActiveLookup.isConstrained(limitationMatch) {
            return topSetReps ?? displayedFirstSetReps
        }
        return displayedFirstSetReps
    }

    /// Replace a linear increase with the engine comeback (or deload) target.
    /// Assisted / negative net-load stays on the advisor suggestion.
    static func adjustedSuggestion(
        advisorSuggestion: InlineProgressionTarget?,
        comebackTier: AdaptiveOverloadEngine.ComebackTier,
        daysSinceLastPerformed: Int?,
        lastWorkingWeightLb: Double?,
        recommendation: AdaptiveOverloadRecommendation?,
        isScheduledDeload: Bool,
        limitationMatch: LimitationMatch = .none,
        consistencyLockActive: Bool = false
    ) -> InlineProgressionTarget? {
        if case .avoid = limitationMatch {
            return nil
        }

        if let lastWorkingWeightLb, lastWorkingWeightLb < -0.000_1 {
            return cappedForLimitation(advisorSuggestion, match: limitationMatch, lastWorkingWeightLb: lastWorkingWeightLb)
        }

        if !consistencyLockActive, comebackTier != .none, let recommendation {
            let last = lastWorkingWeightLb ?? recommendation.targetWeightLb
            let weight = min(recommendation.targetWeightLb, max(0, last))
            let days = daysSinceLastPerformed ?? (comebackTier == .long ? 28 : 14)
            return cappedForLimitation(
                InlineProgressionTarget(
                    weight: weight,
                    reps: recommendation.targetReps,
                    rpe: recommendation.targetRPE,
                    hint: "Comeback — returning after \(days)-day break",
                    suggestsPRAttempt: false
                ),
                match: limitationMatch,
                lastWorkingWeightLb: lastWorkingWeightLb
            )
        }

        if isScheduledDeload {
            if let recommendation, recommendation.kind == .deload {
                let last = lastWorkingWeightLb ?? recommendation.targetWeightLb
                return cappedForLimitation(
                    InlineProgressionTarget(
                        weight: min(recommendation.targetWeightLb, max(0, last)),
                        reps: recommendation.targetReps,
                        rpe: recommendation.targetRPE,
                        hint: recommendation.headline,
                        suggestsPRAttempt: false
                    ),
                    match: limitationMatch,
                    lastWorkingWeightLb: lastWorkingWeightLb
                )
            }
            if let advisorSuggestion, let lastWorkingWeightLb, advisorSuggestion.weight > lastWorkingWeightLb {
                return cappedForLimitation(
                    InlineProgressionTarget(
                        weight: lastWorkingWeightLb,
                        reps: advisorSuggestion.reps,
                        rpe: advisorSuggestion.rpe,
                        hint: advisorSuggestion.hint,
                        suggestsPRAttempt: false
                    ),
                    match: limitationMatch,
                    lastWorkingWeightLb: lastWorkingWeightLb
                )
            }
            if var advisorSuggestion {
                advisorSuggestion.suggestsPRAttempt = false
                return cappedForLimitation(
                    advisorSuggestion,
                    match: limitationMatch,
                    lastWorkingWeightLb: lastWorkingWeightLb
                )
            }
        }

        return cappedForLimitation(
            advisorSuggestion,
            match: limitationMatch,
            lastWorkingWeightLb: lastWorkingWeightLb
        )
    }

    /// Hold or reduce for modify/cap load. Never offers an increase above last working weight.
    private static func cappedForLimitation(
        _ suggestion: InlineProgressionTarget?,
        match: LimitationMatch,
        lastWorkingWeightLb: Double?
    ) -> InlineProgressionTarget? {
        guard case .modifyCapLoad = match else { return suggestion }
        guard let suggestion else { return nil }
        let last = lastWorkingWeightLb ?? suggestion.weight
        let weight = min(suggestion.weight, last)
        let rpe = min(suggestion.rpe ?? 7.0, 7.0)
        if weight + 0.000_1 < suggestion.weight || suggestion.suggestsPRAttempt || (suggestion.rpe ?? 0) > 7.0 {
            return InlineProgressionTarget(
                weight: weight,
                reps: suggestion.reps,
                rpe: rpe,
                hint: suggestion.hint,
                suggestsPRAttempt: false
            )
        }
        var held = suggestion
        held.suggestsPRAttempt = false
        return InlineProgressionTarget(
            weight: weight,
            reps: held.reps,
            rpe: rpe,
            hint: held.hint,
            suggestsPRAttempt: false
        )
    }
}

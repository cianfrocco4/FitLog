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
        hasIncreaseSuggestion: Bool
    ) -> Bool {
        guard hasIncreaseSuggestion else { return false }
        if isScheduledDeload { return false }
        if comebackTier != .none { return false }
        return true
    }

    /// Chip "Last" weight. Comeback / deload reductions are based on the top
    /// working set, so the label must use that same baseline.
    static func chipLastWeightLb(
        displayedFirstSetWeightLb: Double?,
        topWorkingWeightLb: Double?,
        comebackTier: AdaptiveOverloadEngine.ComebackTier,
        isScheduledDeload: Bool
    ) -> Double? {
        if comebackTier != .none || isScheduledDeload {
            return topWorkingWeightLb ?? displayedFirstSetWeightLb
        }
        return displayedFirstSetWeightLb
    }

    /// Chip "Last" reps. Pair with `chipLastWeightLb` so the label is a set that was logged.
    static func chipLastReps(
        displayedFirstSetReps: Int?,
        topSetReps: Int?,
        comebackTier: AdaptiveOverloadEngine.ComebackTier,
        isScheduledDeload: Bool
    ) -> Int? {
        if comebackTier != .none || isScheduledDeload {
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
        isScheduledDeload: Bool
    ) -> InlineProgressionTarget? {
        if let lastWorkingWeightLb, lastWorkingWeightLb < -0.000_1 {
            return advisorSuggestion
        }

        if comebackTier != .none, let recommendation {
            let last = lastWorkingWeightLb ?? recommendation.targetWeightLb
            let weight = min(recommendation.targetWeightLb, max(0, last))
            let days = daysSinceLastPerformed ?? (comebackTier == .long ? 28 : 14)
            return InlineProgressionTarget(
                weight: weight,
                reps: recommendation.targetReps,
                rpe: recommendation.targetRPE,
                hint: "Comeback — returning after \(days)-day break",
                suggestsPRAttempt: false
            )
        }

        if isScheduledDeload {
            if let recommendation, recommendation.kind == .deload {
                let last = lastWorkingWeightLb ?? recommendation.targetWeightLb
                return InlineProgressionTarget(
                    weight: min(recommendation.targetWeightLb, max(0, last)),
                    reps: recommendation.targetReps,
                    rpe: recommendation.targetRPE,
                    hint: recommendation.headline,
                    suggestsPRAttempt: false
                )
            }
            if let advisorSuggestion, let lastWorkingWeightLb, advisorSuggestion.weight > lastWorkingWeightLb {
                return InlineProgressionTarget(
                    weight: lastWorkingWeightLb,
                    reps: advisorSuggestion.reps,
                    rpe: advisorSuggestion.rpe,
                    hint: advisorSuggestion.hint,
                    suggestsPRAttempt: false
                )
            }
            if var advisorSuggestion {
                advisorSuggestion.suggestsPRAttempt = false
                return advisorSuggestion
            }
        }

        return advisorSuggestion
    }
}

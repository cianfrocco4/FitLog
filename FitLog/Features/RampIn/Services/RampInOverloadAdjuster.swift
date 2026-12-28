//
//  RampInOverloadAdjuster.swift
//  FitLog
//
//  Recommend-only post-processor for standalone Ramp-in.
//  Never writes logged sets or auto-applies load.
//

import Foundation

enum RampInOverloadAdjuster {
    struct Outcome: Equatable, Sendable {
        var recommendation: AdaptiveOverloadRecommendation
        var notice: RampInNotice?
        var suppressBeatPrevious: Bool
        var suppressIncreaseSuggestions: Bool
        /// Always false. Ramp-in guidance is recommend-only.
        var didAutoApply: Bool
    }

    static func apply(
        recommendation: AdaptiveOverloadRecommendation,
        envelope: RampInEnvelopeV1,
        lastTopWeightLb: Double,
        lastReps: Int,
        lastSets: Int? = nil,
        displayUnit: WeightDisplayUnit,
        exercise: Exercise? = nil,
        incrementConfiguration: LoadIncrementConfiguration = .default
    ) -> Outcome {
        guard envelope.isActive else {
            return Outcome(
                recommendation: recommendation,
                notice: nil,
                suppressBeatPrevious: false,
                suppressIncreaseSuggestions: false,
                didAutoApply: false
            )
        }

        var adjusted = recommendation
        let last = lastTopWeightLb.isFinite ? max(0, lastTopWeightLb) : 0
        let suggested = RampInCueMath.suggestedLoadLb(
            lastTopWeightLb: last > 0 ? last : recommendation.targetWeightLb,
            completedSessions: envelope.completedSessions,
            plannedSessions: envelope.sessionCount.rawValue,
            exercise: exercise,
            displayUnit: displayUnit,
            incrementConfiguration: incrementConfiguration
        )

        switch recommendation.kind {
        case .increaseLoad, .increaseReps:
            adjusted.kind = .maintain
            adjusted.targetWeightLb = suggested > 0 ? suggested : recommendation.targetWeightLb
            adjusted.targetReps = lastReps
            adjusted.headline = RampInCopy.headline()
        case .proactiveDeload, .holdOrReduce, .techniqueReset, .maintain, .deload:
            if suggested > 0 {
                adjusted.targetWeightLb = min(adjusted.targetWeightLb, suggested)
            }
            if last > 0, adjusted.targetWeightLb + 0.000_1 < last {
                adjusted.kind = .holdOrReduce
            }
            adjusted.headline = RampInCopy.headline()
        }

        adjusted.targetRPE = RampInCueMath.cappedRPE(adjusted.targetRPE)
        let programmedSets = lastSets ?? adjusted.targetSets
        adjusted.targetSets = RampInCueMath.trimmedWorkingSets(
            programmedSets: max(1, programmedSets),
            completedSessions: envelope.completedSessions,
            plannedSessions: envelope.sessionCount.rawValue
        )
        appendFactor(&adjusted, summary: RampInCopy.whyLine(remainingSessions: envelope.remainingSessions))
        appendFactor(&adjusted, summary: RampInCopy.setsHint)
        appendFactor(&adjusted, summary: RampInCopy.disclaimer)
        if adjusted.disclaimer.localizedCaseInsensitiveContains("not medical advice") == false {
            adjusted.disclaimer = RampInCopy.disclaimer
        }

        let notice = RampInNotice(
            headline: adjusted.headline,
            whyLine: RampInCopy.whyLine(remainingSessions: envelope.remainingSessions),
            detail: "\(RampInCopy.loadHint) \(RampInCopy.effortHint) \(RampInCopy.setsHint)",
            accessibilityLabel: "\(adjusted.headline) \(RampInCopy.whyLine(remainingSessions: envelope.remainingSessions)). \(RampInCopy.disclaimer)"
        )
        return Outcome(
            recommendation: adjusted,
            notice: notice,
            suppressBeatPrevious: true,
            suppressIncreaseSuggestions: true,
            didAutoApply: false
        )
    }

    private static func appendFactor(
        _ recommendation: inout AdaptiveOverloadRecommendation,
        summary: String
    ) {
        let factor = AdaptiveFactor(source: .periodization, summary: summary)
        if !recommendation.factors.contains(factor) {
            recommendation.factors.append(factor)
        }
    }
}

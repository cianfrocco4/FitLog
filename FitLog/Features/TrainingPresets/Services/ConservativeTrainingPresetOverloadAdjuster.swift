//
//  ConservativeTrainingPresetOverloadAdjuster.swift
//  FitLog
//
//  Recommend-only post-processor for optional conservative presets.
//  Reuses Ease back in hold / ease progression. Never writes logged sets.
//

import Foundation

enum ConservativeTrainingPresetOverloadAdjuster {
    struct Outcome: Equatable, Sendable {
        var recommendation: AdaptiveOverloadRecommendation
        var notice: ConservativeTrainingPresetNotice?
        var suppressBeatPrevious: Bool
        var suppressIncreaseSuggestions: Bool
        /// Always false. Preset guidance is recommend-only.
        var didAutoApply: Bool
    }

    static func apply(
        recommendation: AdaptiveOverloadRecommendation,
        kind: ConservativeTrainingPresetKind,
        lastTopWeightLb: Double,
        lastReps: Int,
        lastSets: Int? = nil,
        displayUnit: WeightDisplayUnit,
        exercise: Exercise? = nil,
        displayName: String? = nil,
        library: [Exercise] = [],
        incrementConfiguration: LoadIncrementConfiguration = .default,
        limitations: [TrainingLimitation] = []
    ) -> Outcome {
        guard kind.isActive else {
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
        let scaledLast = last > 0 ? last * kind.loadMultiplier : 0

        switch recommendation.kind {
        case .increaseLoad, .increaseReps:
            adjusted.kind = .maintain
            adjusted.targetWeightLb = scaledLast > 0 ? scaledLast : recommendation.targetWeightLb * kind.loadMultiplier
            adjusted.targetReps = lastReps
            adjusted.headline = ConservativeTrainingPresetCopy.headline(kind: kind)
        case .proactiveDeload, .holdOrReduce, .techniqueReset, .maintain, .deload:
            let ceiling = scaledLast > 0 ? scaledLast : adjusted.targetWeightLb * kind.loadMultiplier
            adjusted.targetWeightLb = min(adjusted.targetWeightLb * kind.loadMultiplier, ceiling)
            if last > 0, adjusted.targetWeightLb + 0.000_1 < last {
                adjusted.kind = .holdOrReduce
            }
            adjusted.headline = ConservativeTrainingPresetCopy.headline(kind: kind)
        }

        adjusted.targetRPE = min(adjusted.targetRPE, kind.rpeCap)
        if let lastSets {
            adjusted.targetSets = max(1, min(adjusted.targetSets, lastSets))
        }
        appendFactor(&adjusted, summary: ConservativeTrainingPresetCopy.whyLine(kind: kind))
        appendFactor(&adjusted, summary: ConservativeTrainingPresetCopy.disclaimer)
        if adjusted.disclaimer.localizedCaseInsensitiveContains("not medical advice") == false {
            adjusted.disclaimer = ConservativeTrainingPresetCopy.disclaimer
        }

        let rerounded = reround(
            adjusted,
            lastTopWeightLb: last,
            scaledCeiling: scaledLast,
            displayUnit: displayUnit,
            exercise: exercise,
            incrementConfiguration: incrementConfiguration
        )

        let flaggedNotice: ConservativeTrainingPresetNotice?
        if let exercise {
            flaggedNotice = ConservativeTrainingPresetMatcher.notice(
                for: exercise,
                displayName: displayName,
                library: library,
                kind: kind,
                limitations: limitations
            )
        } else {
            flaggedNotice = nil
        }

        return Outcome(
            recommendation: rerounded,
            notice: flaggedNotice,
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

    private static func reround(
        _ recommendation: AdaptiveOverloadRecommendation,
        lastTopWeightLb: Double,
        scaledCeiling: Double,
        displayUnit: WeightDisplayUnit,
        exercise: Exercise?,
        incrementConfiguration: LoadIncrementConfiguration
    ) -> AdaptiveOverloadRecommendation {
        var adjusted = recommendation
        guard let classified = exercise else { return adjusted }
        let current = adjusted.targetWeightLb
        let snapped = EquipmentLoadIncrementResolver.snapStoredPounds(
            current,
            exercise: classified,
            unit: displayUnit,
            configuration: incrementConfiguration,
            mode: .floor,
            currentWeightLb: lastTopWeightLb,
            increaseEarned: false
        )
        adjusted.targetWeightLb = max(0, snapped)
        if scaledCeiling > 0 {
            adjusted.targetWeightLb = min(adjusted.targetWeightLb, scaledCeiling)
        }
        if lastTopWeightLb > 0 {
            adjusted.targetWeightLb = min(adjusted.targetWeightLb, lastTopWeightLb)
        }
        return adjusted
    }
}

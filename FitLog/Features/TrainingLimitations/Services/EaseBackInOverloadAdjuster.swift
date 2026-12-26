//
//  EaseBackInOverloadAdjuster.swift
//  FitLog
//
//  Recommend-only post-processor for the optional Ease back in ramp.
//  Never writes logged sets or auto-applies load.
//

import Foundation

struct EaseBackInNotice: Equatable, Sendable {
    var headline: String
    var whyLine: String
    var detail: String
    var accessibilityLabel: String
}

enum EaseBackInOverloadAdjuster {
    struct Outcome: Equatable, Sendable {
        var recommendation: AdaptiveOverloadRecommendation
        var notice: EaseBackInNotice?
        var suppressBeatPrevious: Bool
        var suppressIncreaseSuggestions: Bool
        /// Always false. Ramp guidance is recommend-only.
        var didAutoApply: Bool
    }

    static func apply(
        recommendation: AdaptiveOverloadRecommendation,
        ramp: EaseBackInRamp?,
        lastTopWeightLb: Double,
        lastReps: Int,
        lastSets: Int? = nil,
        displayUnit: WeightDisplayUnit,
        exercise: Exercise? = nil,
        incrementConfiguration: LoadIncrementConfiguration = .default
    ) -> Outcome {
        guard let ramp, ramp.isActive else {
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
        let regionTitle = ramp.snapshot.regionTitle

        switch recommendation.kind {
        case .increaseLoad, .increaseReps:
            adjusted.kind = .maintain
            adjusted.targetWeightLb = last
            adjusted.targetReps = lastReps
            adjusted.headline = EaseBackInCopy.headline(regionTitle: regionTitle)
        case .proactiveDeload, .holdOrReduce, .techniqueReset, .maintain, .deload:
            if last > 0 {
                adjusted.targetWeightLb = min(adjusted.targetWeightLb, last)
            }
            if adjusted.targetWeightLb + 0.000_1 < last {
                adjusted.kind = .holdOrReduce
            } else {
                adjusted.kind = .maintain
                adjusted.targetWeightLb = last > 0 ? last : adjusted.targetWeightLb
            }
            adjusted.headline = EaseBackInCopy.headline(regionTitle: regionTitle)
        }

        adjusted.targetRPE = min(adjusted.targetRPE, 7.0)
        if let lastSets {
            adjusted.targetSets = max(1, min(adjusted.targetSets, lastSets))
        }
        appendFactor(
            &adjusted,
            summary: EaseBackInCopy.whyLine(
                regionTitle: regionTitle,
                remainingSessions: ramp.remainingSessions
            )
        )

        let rerounded = reround(
            adjusted,
            lastTopWeightLb: last,
            displayUnit: displayUnit,
            exercise: exercise,
            incrementConfiguration: incrementConfiguration
        )

        let why = EaseBackInCopy.whyLine(
            regionTitle: regionTitle,
            remainingSessions: ramp.remainingSessions
        )
        let notice = EaseBackInNotice(
            headline: rerounded.headline,
            whyLine: why,
            detail: EaseBackInCopy.disclaimer,
            accessibilityLabel: "\(rerounded.headline) \(why). \(EaseBackInCopy.disclaimer)"
        )
        return Outcome(
            recommendation: rerounded,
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

    private static func reround(
        _ recommendation: AdaptiveOverloadRecommendation,
        lastTopWeightLb: Double,
        displayUnit: WeightDisplayUnit,
        exercise: Exercise?,
        incrementConfiguration: LoadIncrementConfiguration
    ) -> AdaptiveOverloadRecommendation {
        var adjusted = recommendation
        let current = adjusted.targetWeightLb
        if abs(current - lastTopWeightLb) < 0.000_1 {
            return adjusted
        }
        guard let classified = exercise else { return adjusted }
        let snapped = EquipmentLoadIncrementResolver.snapStoredPounds(
            current,
            exercise: classified,
            unit: displayUnit,
            configuration: incrementConfiguration,
            mode: current + 0.000_1 < lastTopWeightLb ? .floor : .nearest,
            currentWeightLb: lastTopWeightLb,
            increaseEarned: false
        )
        adjusted.targetWeightLb = min(snapped, max(0, lastTopWeightLb.isFinite ? lastTopWeightLb : snapped))
        if lastTopWeightLb > 0, current + 0.000_1 < lastTopWeightLb {
            adjusted.targetWeightLb = min(adjusted.targetWeightLb, lastTopWeightLb)
        }
        return adjusted
    }
}

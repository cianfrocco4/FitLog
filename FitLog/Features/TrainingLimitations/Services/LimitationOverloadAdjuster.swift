//
//  LimitationOverloadAdjuster.swift
//  FitLog
//
//  Pure post-processor for adaptive overload recommendations. Does not change
//  AdaptiveOverloadEngine.recommend. Missing RPE or Apple Health never alters
//  limitation behavior.
//

import Foundation

struct LimitationNotice: Equatable, Sendable {
    var mode: LimitationMode
    var regions: [LimitationBodyRegion]
    var headline: String
    var detail: String
    var accessibilityLabel: String
}

enum LimitationOverloadAdjuster {
    struct Outcome: Equatable, Sendable {
        var recommendation: AdaptiveOverloadRecommendation
        var notice: LimitationNotice?
        var suppressBeatPrevious: Bool
        var suppressIncreaseSuggestions: Bool
        var offerSwap: Bool
    }

    static func apply(
        recommendation: AdaptiveOverloadRecommendation,
        match: LimitationMatch,
        lastTopWeightLb: Double,
        lastReps: Int,
        lastSets: Int? = nil,
        displayUnit: WeightDisplayUnit
    ) -> Outcome {
        _ = displayUnit
        switch match {
        case .none:
            return Outcome(
                recommendation: recommendation,
                notice: nil,
                suppressBeatPrevious: false,
                suppressIncreaseSuggestions: false,
                offerSwap: false
            )

        case .avoid(let regions):
            let titles = LimitationCopy.joinedRegionTitles(regions)
            let headline = "Flagged to avoid (\(titles)) — swap exercise"
            let notice = LimitationNotice(
                mode: .avoid,
                regions: regions,
                headline: headline,
                detail: LimitationCopy.clinicianNotice,
                accessibilityLabel: "Flagged to avoid, \(titles) limitation. \(LimitationCopy.clinicianNotice)"
            )
            var adjusted = recommendation
            adjusted.headline = headline
            return Outcome(
                recommendation: adjusted,
                notice: notice,
                suppressBeatPrevious: true,
                suppressIncreaseSuggestions: true,
                offerSwap: true
            )

        case .modifyCapLoad(let regions):
            return applyModify(
                recommendation: recommendation,
                regions: regions,
                lastTopWeightLb: lastTopWeightLb,
                lastReps: lastReps,
                lastSets: lastSets
            )
        }
    }

    private static func applyModify(
        recommendation: AdaptiveOverloadRecommendation,
        regions: [LimitationBodyRegion],
        lastTopWeightLb: Double,
        lastReps: Int,
        lastSets: Int?
    ) -> Outcome {
        let titles = LimitationCopy.joinedRegionTitles(regions)
        var adjusted = recommendation
        let isComeback = recommendation.factors.contains {
            $0.summary.localizedCaseInsensitiveContains("Returning after")
        }

        if recommendation.kind == .deload {
            adjusted.targetRPE = min(adjusted.targetRPE, 7.0)
            appendFactor(
                &adjusted,
                summary: "Modify / cap load (\(titles) limitation)"
            )
            return modifyOutcome(
                recommendation: adjusted,
                regions: regions,
                headline: adjusted.headline,
                suppressIncreaseSuggestions: false
            )
        }

        if isComeback {
            adjusted.targetRPE = min(adjusted.targetRPE, 7.0)
            adjusted.targetWeightLb = min(adjusted.targetWeightLb, lastTopWeightLb)
            appendFactor(
                &adjusted,
                summary: "Modify / cap load (\(titles) limitation)"
            )
            return modifyOutcome(
                recommendation: adjusted,
                regions: regions,
                headline: adjusted.headline,
                suppressIncreaseSuggestions: false
            )
        }

        switch recommendation.kind {
        case .increaseLoad, .increaseReps:
            adjusted.kind = .maintain
            adjusted.targetWeightLb = lastTopWeightLb
            adjusted.targetReps = lastReps
            adjusted.headline = "Modify / cap load (\(titles)) — hold last load."
        case .proactiveDeload, .holdOrReduce, .techniqueReset, .maintain, .deload:
            adjusted.targetWeightLb = min(adjusted.targetWeightLb, lastTopWeightLb)
        }

        adjusted.targetRPE = min(adjusted.targetRPE, 7.0)
        if let lastSets {
            adjusted.targetSets = max(1, min(adjusted.targetSets, lastSets))
        }
        appendFactor(
            &adjusted,
            summary: "Modify / cap load — \(titles) limitation"
        )
        return modifyOutcome(
            recommendation: adjusted,
            regions: regions,
            headline: adjusted.headline,
            suppressIncreaseSuggestions: true
        )
    }

    private static func modifyOutcome(
        recommendation: AdaptiveOverloadRecommendation,
        regions: [LimitationBodyRegion],
        headline: String,
        suppressIncreaseSuggestions: Bool
    ) -> Outcome {
        let titles = LimitationCopy.joinedRegionTitles(regions)
        let notice = LimitationNotice(
            mode: .modifyCapLoad,
            regions: regions,
            headline: headline,
            detail: LimitationCopy.clinicianNotice,
            accessibilityLabel: "Modify / cap load, \(titles) limitation. \(LimitationCopy.clinicianNotice)"
        )
        return Outcome(
            recommendation: recommendation,
            notice: notice,
            suppressBeatPrevious: true,
            suppressIncreaseSuggestions: suppressIncreaseSuggestions,
            offerSwap: false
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

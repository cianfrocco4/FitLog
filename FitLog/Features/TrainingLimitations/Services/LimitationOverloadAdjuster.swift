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
        displayUnit: WeightDisplayUnit,
        exercise: Exercise? = nil,
        incrementConfiguration: LoadIncrementConfiguration = .default,
        matchedLimitations: [TrainingLimitation] = []
    ) -> Outcome {
        let outcome: Outcome
        switch match {
        case .none:
            outcome = Outcome(
                recommendation: recommendation,
                notice: nil,
                suppressBeatPrevious: false,
                suppressIncreaseSuggestions: false,
                offerSwap: false
            )

        case .avoid(let regions):
            let titles = noticeTitles(regions: regions, matchedLimitations: matchedLimitations)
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
            outcome = Outcome(
                recommendation: adjusted,
                notice: notice,
                suppressBeatPrevious: true,
                suppressIncreaseSuggestions: true,
                offerSwap: true
            )

        case .modifyCapLoad(let regions):
            outcome = applyModify(
                recommendation: recommendation,
                regions: regions,
                lastTopWeightLb: lastTopWeightLb,
                lastReps: lastReps,
                lastSets: lastSets,
                matchedLimitations: matchedLimitations
            )
        }
        guard case .modifyCapLoad = match else { return outcome }
        return reround(
            outcome,
            lastTopWeightLb: lastTopWeightLb,
            displayUnit: displayUnit,
            exercise: exercise,
            incrementConfiguration: incrementConfiguration
        )
    }

    private static func applyModify(
        recommendation: AdaptiveOverloadRecommendation,
        regions: [LimitationBodyRegion],
        lastTopWeightLb: Double,
        lastReps: Int,
        lastSets: Int?,
        matchedLimitations: [TrainingLimitation]
    ) -> Outcome {
        let titles = noticeTitles(regions: regions, matchedLimitations: matchedLimitations)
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
                suppressIncreaseSuggestions: false,
                matchedLimitations: matchedLimitations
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
                suppressIncreaseSuggestions: false,
                matchedLimitations: matchedLimitations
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
            suppressIncreaseSuggestions: true,
            matchedLimitations: matchedLimitations
        )
    }

    private static func modifyOutcome(
        recommendation: AdaptiveOverloadRecommendation,
        regions: [LimitationBodyRegion],
        headline: String,
        suppressIncreaseSuggestions: Bool,
        matchedLimitations: [TrainingLimitation] = []
    ) -> Outcome {
        let titles = noticeTitles(regions: regions, matchedLimitations: matchedLimitations)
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

    private static func noticeTitles(
        regions: [LimitationBodyRegion],
        matchedLimitations: [TrainingLimitation]
    ) -> String {
        if matchedLimitations.isEmpty {
            return LimitationCopy.joinedRegionTitles(regions)
        }
        return LimitationCopy.joinedFlaggedTitles(from: matchedLimitations)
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

    /// Re-round computed limitation targets onto loadable increments.
    /// Holding the last logged load is left unchanged so a previously logged
    /// off-step weight is not rewritten.
    private static func reround(
        _ outcome: Outcome,
        lastTopWeightLb: Double,
        displayUnit: WeightDisplayUnit,
        exercise: Exercise?,
        incrementConfiguration: LoadIncrementConfiguration
    ) -> Outcome {
        var adjusted = outcome
        let current = adjusted.recommendation.targetWeightLb
        if abs(current - lastTopWeightLb) < 0.000_1 {
            return adjusted
        }
        // Without the library exercise, keep the engine's already-snapped target.
        // A blank stub would classify as fallback and can leave the equipment grid.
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
        adjusted.recommendation.targetWeightLb = min(snapped, max(0, lastTopWeightLb.isFinite ? lastTopWeightLb : snapped))
        if lastTopWeightLb > 0, current + 0.000_1 < lastTopWeightLb {
            adjusted.recommendation.targetWeightLb = min(
                adjusted.recommendation.targetWeightLb,
                lastTopWeightLb
            )
        }
        return adjusted
    }
}

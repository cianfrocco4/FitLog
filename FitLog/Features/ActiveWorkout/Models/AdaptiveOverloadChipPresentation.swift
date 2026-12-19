//
//  AdaptiveOverloadChipPresentation.swift
//  FitLog
//
//  Maps AdaptiveOverloadEngine output into a compact logger chip.
//

import Foundation

struct AdaptiveOverloadChipModel: Equatable, Sendable {
    var kind: AdaptiveOverloadKind
    var title: String
    var detail: String
    var headline: String
    var rationaleLines: [String]
    var targetWeightLb: Double
    var targetReps: Int
    var displayWeight: Double
    var unitLabel: String
    var accessibilityLabel: String
    var accessibilityHint: String
}

enum AdaptiveOverloadChipPresentation {
    /// Actionable kinds the logger should surface. `.maintain` stays hidden so the
    /// existing progression chip and "Log suggested set now" keep their layout.
    static func isActionable(_ kind: AdaptiveOverloadKind) -> Bool {
        switch kind {
        case .increaseLoad, .increaseReps, .holdOrReduce, .deload, .proactiveDeload, .techniqueReset:
            return true
        case .maintain:
            return false
        }
    }

    static func chip(
        from recommendation: AdaptiveOverloadRecommendation,
        displayUnit: WeightDisplayUnit,
        lastWorkingWeightLb: Double? = nil
    ) -> AdaptiveOverloadChipModel? {
        guard isActionable(recommendation.kind) else { return nil }
        // Assisted sets store negative net load. The engine clamps those targets
        // to 0, so a chip would relabel assistance as unweighted bodyweight.
        if let lastWorkingWeightLb, lastWorkingWeightLb < -0.000_1 {
            return nil
        }
        // Bodyweight sets store net load, so 0 lb is a valid unweighted target.
        guard recommendation.targetWeightLb.isFinite,
              recommendation.targetWeightLb >= 0,
              recommendation.targetReps > 0
        else { return nil }

        let displayWeight = WeightStoreConversion.displayValue(
            storedPounds: recommendation.targetWeightLb,
            unit: displayUnit
        )
        let weightText = WeightStoreConversion.formatPlateDisplay(displayWeight)
        let unitLabel = displayUnit.shortLabel
        let title = chipTitle(
            kind: recommendation.kind,
            weightText: weightText,
            unitLabel: unitLabel,
            reps: recommendation.targetReps,
            displayWeight: displayWeight
        )
        let loadPhrase = loadPhrase(
            weightText: weightText,
            unitLabel: unitLabel,
            displayWeight: displayWeight
        )
        let rationale = recommendation.factors.map(\.summary)
        let accessibility = [
            title,
            recommendation.headline,
            "Applies \(loadPhrase) for \(recommendation.targetReps) reps",
        ].joined(separator: ". ")

        return AdaptiveOverloadChipModel(
            kind: recommendation.kind,
            title: title,
            detail: recommendation.headline,
            headline: recommendation.headline,
            rationaleLines: rationale,
            targetWeightLb: recommendation.targetWeightLb,
            targetReps: recommendation.targetReps,
            displayWeight: displayWeight,
            unitLabel: unitLabel,
            accessibilityLabel: accessibility,
            accessibilityHint: "Prefills the next set with this adaptive target"
        )
    }

    static func chipTitle(
        kind: AdaptiveOverloadKind,
        weightText: String,
        unitLabel: String,
        reps: Int,
        displayWeight: Double = 1
    ) -> String {
        let load = "\(loadPhrase(weightText: weightText, unitLabel: unitLabel, displayWeight: displayWeight)) × \(reps)"
        switch kind {
        case .increaseLoad:
            return "Add load · \(load)"
        case .increaseReps:
            return "Add a rep · \(load)"
        case .holdOrReduce:
            return "Hold · \(load)"
        case .deload, .proactiveDeload:
            return "Deload · \(load)"
        case .techniqueReset:
            return "Reset · \(load)"
        case .maintain:
            return load
        }
    }

    static func loadPhrase(
        weightText: String,
        unitLabel: String,
        displayWeight: Double
    ) -> String {
        if abs(displayWeight) < 0.000_1 {
            return "BW"
        }
        return "\(weightText) \(unitLabel)"
    }
}

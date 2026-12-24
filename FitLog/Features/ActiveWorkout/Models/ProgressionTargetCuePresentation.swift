//
//  ProgressionTargetCuePresentation.swift
//  FitLog
//
//  Whisper-quiet single-line progression target under the exercise title.
//  Uses existing advisor / engine output; never invents a load jump.
//

import Foundation

struct ProgressionTargetCue: Equatable, Sendable {
    var line: String
    var accessibilityLabel: String
    var isPaused: Bool
    var isLimited: Bool
}

enum ProgressionTargetCuePresentation {
    /// Builds the calm target line. Returns `nil` for cardio rows and when
    /// there is nothing honest to show.
    static func cue(
        recommendedSets: Int,
        recommendedReps: String,
        suggestion: InlineProgressionTarget?,
        lastWorkingWeightLb: Double?,
        lastWorkingReps: Int?,
        unit: WeightDisplayUnit,
        limitationMatch: LimitationMatch,
        consistencyLockPaused: Bool,
        isCardio: Bool
    ) -> ProgressionTargetCue? {
        guard !isCardio else { return nil }

        if case .avoid = limitationMatch {
            return ProgressionTargetCue(
                line: "Limited · skip or swap",
                accessibilityLabel: "Training limitation active. Skip or swap this exercise.",
                isPaused: consistencyLockPaused,
                isLimited: true
            )
        }

        let sets = max(0, recommendedSets)
        let parsedPlanReps = parseReps(recommendedReps)

        if consistencyLockPaused {
            return pausedCue(
                sets: sets,
                planReps: parsedPlanReps,
                lastWorkingWeightLb: lastWorkingWeightLb,
                lastWorkingReps: lastWorkingReps,
                unit: unit,
                limitationMatch: limitationMatch
            )
        }

        if let suggestion, suggestion.reps > 0 {
            let reps = suggestion.reps
            let weightLb = cappedWeight(
                suggestion.weight,
                lastWorkingWeightLb: lastWorkingWeightLb,
                limitationMatch: limitationMatch
            )
            return formattedCue(
                sets: sets,
                reps: reps,
                weightLb: weightLb,
                unit: unit,
                prefix: LimitationActiveLookup.isConstrained(limitationMatch) ? "Limited · Target" : "Target",
                isPaused: false,
                isLimited: LimitationActiveLookup.isConstrained(limitationMatch)
            )
        }

        if let lastWorkingReps, lastWorkingReps > 0 {
            return formattedCue(
                sets: sets,
                reps: parsedPlanReps ?? lastWorkingReps,
                weightLb: lastWorkingWeightLb,
                unit: unit,
                prefix: LimitationActiveLookup.isConstrained(limitationMatch) ? "Limited · Target" : "Target",
                isPaused: false,
                isLimited: LimitationActiveLookup.isConstrained(limitationMatch)
            )
        }

        if sets > 0, let parsedPlanReps {
            return formattedCue(
                sets: sets,
                reps: parsedPlanReps,
                weightLb: nil,
                unit: unit,
                prefix: "Target",
                isPaused: false,
                isLimited: false
            )
        }

        return nil
    }

    static func parseReps(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let parts = trimmed
            .split(separator: "-")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .compactMap { Int($0) }
        if parts.count >= 2 {
            return (parts[0] + parts[1]) / 2
        }
        if let first = parts.first, first > 0 { return first }
        if let value = Int(trimmed), value > 0 { return value }
        return nil
    }

    // MARK: - Private

    private static func pausedCue(
        sets: Int,
        planReps: Int?,
        lastWorkingWeightLb: Double?,
        lastWorkingReps: Int?,
        unit: WeightDisplayUnit,
        limitationMatch: LimitationMatch
    ) -> ProgressionTargetCue? {
        let reps = lastWorkingReps ?? planReps
        guard let reps, reps > 0 else {
            return ProgressionTargetCue(
                line: "Paused · hold last loads",
                accessibilityLabel: "Consistency Lock is paused. Hold last loads.",
                isPaused: true,
                isLimited: LimitationActiveLookup.isConstrained(limitationMatch)
            )
        }
        let cue = formattedCue(
            sets: sets,
            reps: reps,
            weightLb: lastWorkingWeightLb,
            unit: unit,
            prefix: "Paused · Target",
            isPaused: true,
            isLimited: LimitationActiveLookup.isConstrained(limitationMatch)
        )
        return cue
    }

    private static func cappedWeight(
        _ suggestedLb: Double,
        lastWorkingWeightLb: Double?,
        limitationMatch: LimitationMatch
    ) -> Double {
        guard case .modifyCapLoad = limitationMatch else { return suggestedLb }
        guard let lastWorkingWeightLb else { return suggestedLb }
        return min(suggestedLb, lastWorkingWeightLb)
    }

    private static func formattedCue(
        sets: Int,
        reps: Int,
        weightLb: Double?,
        unit: WeightDisplayUnit,
        prefix: String,
        isPaused: Bool,
        isLimited: Bool
    ) -> ProgressionTargetCue {
        let scheme: String = {
            if sets > 0 {
                return "\(sets)×\(reps)"
            }
            return "\(reps)"
        }()

        let loadPhrase: String? = {
            guard let weightLb, weightLb.isFinite else { return nil }
            let display = WeightStoreConversion.displayValue(storedPounds: weightLb, unit: unit)
            if abs(display) < 0.05 {
                return "BW"
            }
            if display < 0 {
                return "−\(WeightStoreConversion.formatPlateDisplay(-display)) \(unit.shortLabel)"
            }
            return "\(WeightStoreConversion.formatPlateDisplay(display)) \(unit.shortLabel)"
        }()

        let line: String
        if let loadPhrase {
            line = "\(prefix): \(scheme) @ \(loadPhrase)"
        } else {
            line = "\(prefix): \(scheme)"
        }

        return ProgressionTargetCue(
            line: line,
            accessibilityLabel: line.replacingOccurrences(of: "×", with: " by ").replacingOccurrences(of: "@", with: "at"),
            isPaused: isPaused,
            isLimited: isLimited
        )
    }
}

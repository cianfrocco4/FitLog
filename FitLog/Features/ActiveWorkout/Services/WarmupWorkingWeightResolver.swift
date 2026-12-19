//
//  WarmupWorkingWeightResolver.swift
//  FitLog
//
//  Working-load source priority for the warm-up calculator sheet.
//

import Foundation

enum WarmupWorkingWeightSource: Equatable, Sendable {
    case inlineDraft
    case sessionWorkingSet
    case lastSession
    case progressionTarget
    case manual
}

struct WarmupWorkingWeightResolution: Equatable, Sendable {
    /// Stored pounds. Nil when the sheet must ask for a target working weight.
    var storedPounds: Double?
    var source: WarmupWorkingWeightSource
}

enum WarmupWorkingWeightResolver {
    /// Priority: inline draft (> 0) → first session working set → last session / progression → manual.
    static func resolve(
        draftDisplayWeight: Double?,
        displayUnit: WeightDisplayUnit,
        sessionLog: ExerciseLog,
        lastSessionWorkingWeightLb: Double?,
        progressionTargetLb: Double?
    ) -> WarmupWorkingWeightResolution {
        if let draftDisplayWeight, draftDisplayWeight > 0 {
            let stored = WeightStoreConversion.storedPounds(
                displayValue: draftDisplayWeight,
                unit: displayUnit
            )
            if stored > 0 {
                return WarmupWorkingWeightResolution(storedPounds: stored, source: .inlineDraft)
            }
        }

        if let sessionWeight = sessionLog.loggedSets.first(where: {
            $0.countsTowardRecommendedSets && $0.weight > 0
        })?.weight {
            return WarmupWorkingWeightResolution(storedPounds: sessionWeight, source: .sessionWorkingSet)
        }

        if let lastSessionWorkingWeightLb, lastSessionWorkingWeightLb > 0 {
            return WarmupWorkingWeightResolution(
                storedPounds: lastSessionWorkingWeightLb,
                source: .lastSession
            )
        }

        if let progressionTargetLb, progressionTargetLb > 0 {
            return WarmupWorkingWeightResolution(
                storedPounds: progressionTargetLb,
                source: .progressionTarget
            )
        }

        return WarmupWorkingWeightResolution(storedPounds: nil, source: .manual)
    }

    static func leadingWarmupCount(in log: ExerciseLog) -> Int {
        var count = 0
        for set in log.loggedSets {
            guard set.setType == .warmup else { break }
            count += 1
        }
        return count
    }
}

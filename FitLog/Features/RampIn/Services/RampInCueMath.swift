//
//  RampInCueMath.swift
//  FitLog
//
//  Recommend-only Ramp-in cue math: ~80–85% load, RPE 6–7, 1–2 fewer sets.
//

import Foundation

enum RampInCueMath {
    static let earlyLoadMultiplier = 0.80
    static let laterLoadMultiplier = 0.85
    static let rpeFloor = 6.0
    static let rpeCap = 7.0

    /// First half of the ramp uses the lighter end of the 80–85% band.
    static func loadMultiplier(completedSessions: Int, plannedSessions: Int) -> Double {
        let planned = max(1, plannedSessions)
        let completed = min(max(0, completedSessions), planned)
        if completed * 2 < planned {
            return earlyLoadMultiplier
        }
        return laterLoadMultiplier
    }

    static func setReduction(completedSessions: Int, plannedSessions: Int) -> Int {
        let planned = max(1, plannedSessions)
        let completed = min(max(0, completedSessions), planned)
        if completed * 2 < planned {
            return 2
        }
        return 1
    }

    static func trimmedWorkingSets(
        programmedSets: Int,
        completedSessions: Int,
        plannedSessions: Int
    ) -> Int {
        let programmed = max(1, programmedSets)
        let reduction = setReduction(
            completedSessions: completedSessions,
            plannedSessions: plannedSessions
        )
        return max(1, programmed - reduction)
    }

    static func suggestedLoadLb(
        lastTopWeightLb: Double,
        completedSessions: Int,
        plannedSessions: Int,
        exercise: Exercise? = nil,
        displayUnit: WeightDisplayUnit = .pounds,
        incrementConfiguration: LoadIncrementConfiguration = .default
    ) -> Double {
        let last = lastTopWeightLb.isFinite ? max(0, lastTopWeightLb) : 0
        guard last > 0 else { return 0 }
        let scaled = last * loadMultiplier(
            completedSessions: completedSessions,
            plannedSessions: plannedSessions
        )
        guard let exercise else { return scaled }
        let snapped = EquipmentLoadIncrementResolver.snapStoredPounds(
            scaled,
            exercise: exercise,
            unit: displayUnit,
            configuration: incrementConfiguration,
            mode: .floor,
            currentWeightLb: last,
            increaseEarned: false
        )
        return min(max(0, snapped), last)
    }

    static func cappedRPE(_ targetRPE: Double) -> Double {
        let value = targetRPE.isFinite ? targetRPE : rpeCap
        return min(max(value, 0), rpeCap)
    }
}

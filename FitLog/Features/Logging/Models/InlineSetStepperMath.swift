//
//  InlineSetStepperMath.swift
//  FitLog
//
//  Unit-aware inline weight and rep stepper math. Display units only —
//  storage conversion stays with the caller.
//

import Foundation

enum InlineSetStepperMath {
    static let maxReps = 50
    /// Timed holds store seconds in `reps` and routinely exceed the rep cap.
    static let maxTimedSeconds = 3_600

    static func maxCount(for setType: ExerciseSetType) -> Int {
        setType == .timed ? maxTimedSeconds : maxReps
    }

    /// Fine plate / micro-load step shown as the inner stepper pair.
    static func smallWeightStep(unit: WeightDisplayUnit) -> Double {
        switch unit {
        case .pounds: return 2.5
        case .kilograms: return 1.25
        }
    }

    /// Coarser gym step shown as the outer stepper pair.
    static func largeWeightStep(unit: WeightDisplayUnit) -> Double {
        switch unit {
        case .pounds: return 5.0
        case .kilograms: return 2.5
        }
    }

    /// Applies `delta` in display units. Bilateral and added-load values never
    /// go below zero. Assisted / signed net load may stay negative when
    /// `allowsNegative` is true.
    static func adjustedWeight(
        _ current: Double,
        delta: Double,
        unit: WeightDisplayUnit,
        allowsNegative: Bool = false
    ) -> Double {
        let base = current.isFinite ? current : 0
        let step = delta.isFinite ? delta : 0
        let next = base + step
        if allowsNegative {
            return WeightStoreConversion.clampSignedNetDisplay(next, unit: unit)
        }
        return WeightStoreConversion.clampNonNegativeDisplay(max(0, next), unit: unit)
    }

    static func adjustedReps(
        _ current: Int,
        delta: Int,
        setType: ExerciseSetType = .working
    ) -> Int {
        min(maxCount(for: setType), max(0, current + delta))
    }

    static func stepLabel(_ step: Double) -> String {
        WeightStoreConversion.formatPlateDisplay(step)
    }
}

//
//  DropSetWeightCalculator.swift
//  FitLog
//
//  −20% drop-set load, snapped to 2.5 lb / 1.25 kg plate steps.
//

import Foundation

enum DropSetWeightCalculator {
    static let dropFraction = 0.20

    /// Parent stored-pound load reduced by 20%, then rounded with `WeightStoreConversion`.
    static func droppedStoredPounds(
        from parentStoredPounds: Double,
        displayUnit: WeightDisplayUnit
    ) -> Double {
        let reduced = max(0, parentStoredPounds * (1 - dropFraction))
        return WeightStoreConversion.roundedStoredPounds(reduced, displayUnit: displayUnit)
    }
}

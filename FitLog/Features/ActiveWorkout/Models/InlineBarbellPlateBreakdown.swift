//
//  InlineBarbellPlateBreakdown.swift
//  FitLog
//
//  Quiet one-line barbell plate math for the focused Weight field.
//  Uses PlateCalculator so the sheet and inline line share one source of truth.
//

import Foundation

enum InlineBarbellPlateBreakdown {
    static func line(
        isBarbell: Bool,
        enteredWeight: Double,
        unit: WeightDisplayUnit,
        barWeight: Double? = nil
    ) -> String? {
        guard isBarbell else { return nil }
        let bar = barWeight ?? PlateCalculator.defaultBarWeight(unit: unit)
        guard enteredWeight + 0.000_1 >= bar else { return nil }

        let unitLabel = unit.shortLabel
        let barText = "\(WeightStoreConversion.formatPlateDisplay(bar)) \(unitLabel) bar"
        let plates = PlateCalculator.platesPerSide(
            targetTotalDisplay: enteredWeight,
            barDisplay: bar,
            unit: unit
        )
        let perSide = plates.flatMap { plate in
            Array(repeating: WeightStoreConversion.formatPlateDisplay(plate.size), count: plate.count)
        }
        if perSide.isEmpty {
            return barText
        }
        return "\(barText) + \(perSide.joined(separator: " + ")) per side"
    }
}

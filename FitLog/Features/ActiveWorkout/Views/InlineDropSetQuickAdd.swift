//
//  InlineDropSetQuickAdd.swift
//  FitLog
//
//  Nested ↳ Drop rows for already-logged drop segments.
//

import SwiftUI

struct NestedDropSetSubRow: View {
    let segment: DropSetSegment
    let dropIndex: Int
    let unit: WeightDisplayUnit

    var body: some View {
        let displayW = WeightStoreConversion.displayValue(storedPounds: segment.weight, unit: unit)
        let summary = "\(WeightStoreConversion.formatPlateDisplay(displayW)) \(unit.shortLabel) × \(segment.reps)"
        HStack(spacing: CarbideSpacing.xs) {
            Text("↳ Drop")
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.primaryText)
            Text(summary)
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.secondaryText)
            Spacer()
        }
        .padding(.leading, CarbideSpacing.sm)
        .accessibilityLabel("Drop \(dropIndex), \(summary)")
    }
}

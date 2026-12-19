//
//  InlineDropSetQuickAdd.swift
//  FitLog
//
//  Compact + Drop control and nested ↳ Drop rows for the active logger.
//

import SwiftUI

struct InlineDropSetQuickAddButton: View {
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            Text("+ Drop")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.purple)
                .frame(minWidth: 44, minHeight: 32)
                .padding(.horizontal, 8)
                .background(Color.purple.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add drop set")
        .accessibilityHint("Opens a lighter drop pre-filled at 20 percent less weight")
    }
}

struct InlineDropSetMiniRow: View {
    let unit: WeightDisplayUnit
    @Binding var weightDisplay: Double
    @Binding var reps: Int
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text("↳ Drop")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.purple)
            TextField("Wt", value: $weightDisplay, format: .number.precision(.fractionLength(0...2)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(minWidth: 52, minHeight: 32)
                .padding(6)
                .background(Color(.systemGray5), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityLabel("Drop weight")
            Text(unit.shortLabel)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text("×")
                .font(.caption.weight(.semibold))
            TextField("Reps", value: $reps, format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .frame(minWidth: 44, minHeight: 32)
                .padding(6)
                .background(Color(.systemGray5), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityLabel("Drop reps")
            Button(action: onConfirm) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(reps > 0 ? Color.purple : Color.secondary)
                    .frame(minWidth: 44, minHeight: 32)
            }
            .buttonStyle(.plain)
            .disabled(reps <= 0)
            .accessibilityLabel("Confirm drop set")
            Button("Cancel", action: onCancel)
                .font(.caption)
                .accessibilityLabel("Cancel drop set")
        }
        .padding(8)
        .background(Color.purple.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct NestedDropSetSubRow: View {
    let segment: DropSetSegment
    let dropIndex: Int
    let unit: WeightDisplayUnit

    var body: some View {
        let displayW = WeightStoreConversion.displayValue(storedPounds: segment.weight, unit: unit)
        let summary = "\(WeightStoreConversion.formatPlateDisplay(displayW)) \(unit.shortLabel) × \(segment.reps)"
        HStack(spacing: 8) {
            Text("↳ Drop")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.purple)
            Text(summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.leading, 12)
        .accessibilityLabel("Drop \(dropIndex), \(summary)")
    }
}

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
                .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
                .padding(.vertical, CarbideSpacing.pillVerticalPadding)
                .carbideTapTarget()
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
        HStack(spacing: CarbideSpacing.xs) {
            Text("↳ Drop")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.purple)
            TextField("Wt", value: $weightDisplay, format: .number.precision(.fractionLength(0...2)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .carbideTabularNumericPill()
                .frame(minWidth: 52, minHeight: 32)
                .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
                .padding(.vertical, CarbideSpacing.pillVerticalPadding)
                .background(FitlogPalette.subtleFill, in: RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous))
                .accessibilityLabel("Drop weight")
            Text(unit.shortLabel)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text("×")
                .font(.caption.weight(.semibold))
            TextField("Reps", value: $reps, format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .carbideTabularNumericPill()
                .frame(minWidth: 44, minHeight: 32)
                .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
                .padding(.vertical, CarbideSpacing.pillVerticalPadding)
                .background(FitlogPalette.subtleFill, in: RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous))
                .accessibilityLabel("Drop reps")
            Button(action: onConfirm) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(reps > 0 ? Color.purple : Color.secondary)
                    .carbideTapTarget()
            }
            .buttonStyle(.plain)
            .disabled(reps <= 0)
            .accessibilityLabel("Confirm drop set")
            Button("Cancel", action: onCancel)
                .carbideCaption()
                .accessibilityLabel("Cancel drop set")
        }
        .padding(CarbideSpacing.xs)
        .background(Color.purple.opacity(0.08), in: RoundedRectangle(cornerRadius: CarbideRadius.cardCompact, style: .continuous))
    }
}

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
                .foregroundStyle(.purple)
            Text(summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.leading, CarbideSpacing.sm)
        .accessibilityLabel("Drop \(dropIndex), \(summary)")
    }
}

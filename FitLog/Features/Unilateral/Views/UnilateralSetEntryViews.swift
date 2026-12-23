//
//  UnilateralSetEntryViews.swift
//  FitLog
//
//  Left / right weight and reps entry for unilateral exercises. Bilateral
//  logger rows stay on the existing single-load layout.
//

import SwiftUI

struct UnilateralSetEntryFields: View {
    let unitLabel: String
    @Binding var leftWeightText: String
    @Binding var leftRepsText: String
    @Binding var rightWeightText: String
    @Binding var rightRepsText: String
    var onLeftWeightChange: (String) -> Void
    var onLeftRepsChange: (String) -> Void
    var onRightWeightChange: (String) -> Void
    var onRightRepsChange: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            sideRow(
                side: .left,
                weightText: $leftWeightText,
                repsText: $leftRepsText,
                onWeightChange: onLeftWeightChange,
                onRepsChange: onLeftRepsChange
            )
            sideRow(
                side: .right,
                weightText: $rightWeightText,
                repsText: $rightRepsText,
                onWeightChange: onRightWeightChange,
                onRepsChange: onRightRepsChange
            )
        }
    }

    private func sideRow(
        side: ExerciseSide,
        weightText: Binding<String>,
        repsText: Binding<String>,
        onWeightChange: @escaping (String) -> Void,
        onRepsChange: @escaping (String) -> Void
    ) -> some View {
        HStack(alignment: .center, spacing: 6) {
            Text(side.shortLabel)
                .font(.caption.weight(.bold))
                .foregroundStyle(FitlogPalette.accent)
                .frame(width: 28, alignment: .leading)
                .accessibilityHidden(true)
            TextField("Wt", text: weightText)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(minWidth: 44, minHeight: 36)
                .padding(EdgeInsets(top: 7, leading: 9, bottom: 7, trailing: 9))
                .background(FitlogPalette.subtleFill)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .accessibilityLabel("\(side.displayName) weight, \(unitLabel)")
                .onChange(of: weightText.wrappedValue) { _, raw in
                    onWeightChange(raw)
                }
            TextField("Reps", text: repsText)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .frame(minWidth: 36, minHeight: 36)
                .padding(EdgeInsets(top: 7, leading: 9, bottom: 7, trailing: 9))
                .background(FitlogPalette.subtleFill)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .accessibilityLabel("\(side.displayName) reps")
                .onChange(of: repsText.wrappedValue) { _, raw in
                    onRepsChange(raw)
                }
        }
    }
}

struct UnilateralLoggedSetSummary: View {
    let entry: UnilateralSetEntry
    let unit: WeightDisplayUnit

    var body: some View {
        Text(UnilateralLogging.historySummary(for: entry, unit: unit))
            .font(.caption.weight(.medium).monospacedDigit())
            .foregroundStyle(FitlogPalette.primaryText)
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .accessibilityLabel(UnilateralLogging.historySummary(for: entry, unit: unit))
    }
}

struct UnilateralPRCaption: View {
    let caption: String

    var body: some View {
        Text(caption)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(FitlogPalette.highlight)
            .accessibilityLabel(caption)
    }
}

#Preview("Unilateral fields") {
    UnilateralSetEntryFields(
        unitLabel: "lb",
        leftWeightText: .constant("40"),
        leftRepsText: .constant("10"),
        rightWeightText: .constant("35"),
        rightRepsText: .constant("9"),
        onLeftWeightChange: { _ in },
        onLeftRepsChange: { _ in },
        onRightWeightChange: { _ in },
        onRightRepsChange: { _ in }
    )
    .padding()
}

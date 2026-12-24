//
//  InlineSetStepperBar.swift
//  FitLog
//
//  Inline ± weight and ± rep steppers for the upcoming set row.
//

import SwiftUI

struct InlineSetStepperBar: View {
    let unit: WeightDisplayUnit
    let displayWeight: Double
    let reps: Int
    var allowsNegativeWeight: Bool = false
    var weightCaption: String? = nil
    var repsCaption: String = "reps"
    var identifierPrefix: String = "fitlog.workout.inline"
    let onAdjustWeight: (Double) -> Void
    let onAdjustReps: (Int) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let stacked = dynamicTypeSize >= .accessibility1
        Group {
            if stacked {
                VStack(alignment: .leading, spacing: 8) {
                    weightCluster
                    repsCluster
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: 8) {
                        weightCluster
                        repsCluster
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        weightCluster
                        repsCluster
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var weightCluster: some View {
        HStack(spacing: 4) {
            stepperButton(
                title: "−\(InlineSetStepperMath.stepLabel(InlineSetStepperMath.largeWeightStep(unit: unit)))",
                accessibilityLabel: "Decrease weight by \(InlineSetStepperMath.stepLabel(InlineSetStepperMath.largeWeightStep(unit: unit))) \(unit.shortLabel)",
                identifier: "\(identifierPrefix).weight.minusLarge"
            ) {
                onAdjustWeight(-InlineSetStepperMath.largeWeightStep(unit: unit))
            }
            stepperButton(
                title: "−\(InlineSetStepperMath.stepLabel(InlineSetStepperMath.smallWeightStep(unit: unit)))",
                accessibilityLabel: "Decrease weight by \(InlineSetStepperMath.stepLabel(InlineSetStepperMath.smallWeightStep(unit: unit))) \(unit.shortLabel)",
                identifier: "\(identifierPrefix).weight.minusSmall"
            ) {
                onAdjustWeight(-InlineSetStepperMath.smallWeightStep(unit: unit))
            }
            Text(weightCaption ?? WeightStoreConversion.formatPlateDisplay(displayWeight))
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(FitlogPalette.primaryText)
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityLabel("Weight \(WeightStoreConversion.formatPlateDisplay(displayWeight)) \(unit.shortLabel)")
            stepperButton(
                title: "+\(InlineSetStepperMath.stepLabel(InlineSetStepperMath.smallWeightStep(unit: unit)))",
                accessibilityLabel: "Increase weight by \(InlineSetStepperMath.stepLabel(InlineSetStepperMath.smallWeightStep(unit: unit))) \(unit.shortLabel)",
                identifier: "\(identifierPrefix).weight.plusSmall"
            ) {
                onAdjustWeight(InlineSetStepperMath.smallWeightStep(unit: unit))
            }
            stepperButton(
                title: "+\(InlineSetStepperMath.stepLabel(InlineSetStepperMath.largeWeightStep(unit: unit)))",
                accessibilityLabel: "Increase weight by \(InlineSetStepperMath.stepLabel(InlineSetStepperMath.largeWeightStep(unit: unit))) \(unit.shortLabel)",
                identifier: "\(identifierPrefix).weight.plusLarge"
            ) {
                onAdjustWeight(InlineSetStepperMath.largeWeightStep(unit: unit))
            }
        }
    }

    private var repsCluster: some View {
        HStack(spacing: 4) {
            stepperButton(
                title: "−1",
                accessibilityLabel: "Decrease \(repsCaption) by 1",
                identifier: "\(identifierPrefix).reps.minus"
            ) {
                onAdjustReps(-1)
            }
            Text("\(reps)")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(FitlogPalette.primaryText)
                .frame(minWidth: 36, minHeight: 44)
                .accessibilityLabel("\(reps) \(repsCaption)")
            stepperButton(
                title: "+1",
                accessibilityLabel: "Increase \(repsCaption) by 1",
                identifier: "\(identifierPrefix).reps.plus"
            ) {
                onAdjustReps(1)
            }
        }
    }

    private func stepperButton(
        title: String,
        accessibilityLabel: String,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(FitlogPalette.primaryText)
                .frame(minWidth: 44, minHeight: 44)
                .background(FitlogPalette.subtleFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint("Adjusts the upcoming set without opening the full log")
        .accessibilityIdentifier(identifier)
    }
}

#Preview("Pounds") {
    InlineSetStepperBar(
        unit: .pounds,
        displayWeight: 135,
        reps: 8,
        onAdjustWeight: { _ in },
        onAdjustReps: { _ in }
    )
    .padding()
}

#Preview("Kilograms dark") {
    InlineSetStepperBar(
        unit: .kilograms,
        displayWeight: 60,
        reps: 5,
        onAdjustWeight: { _ in },
        onAdjustReps: { _ in }
    )
    .padding()
    .background(FitlogPalette.canvas)
    .preferredColorScheme(.dark)
}

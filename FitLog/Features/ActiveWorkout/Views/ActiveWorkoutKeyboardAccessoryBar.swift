//
//  ActiveWorkoutKeyboardAccessoryBar.swift
//  FitLog
//
//  Compact keyboard accessory for inline Weight and Reps editing.
//

import SwiftUI

struct ActiveWorkoutKeyboardAccessoryBar: View {
    let presentation: ActiveWorkoutKeyboardAccessoryPresentation
    var onPlates: () -> Void = {}
    var onAdjustWeight: (Double) -> Void = { _ in }
    var onNext: () -> Void = {}
    var onEffort: () -> Void = {}
    var onAdjustReps: (Int) -> Void = { _ in }
    var onLogSet: () -> Void = {}

    var body: some View {
        HStack(spacing: CarbideSpacing.xs) {
            if presentation.showsPlates {
                accessoryButton("Plates", action: onPlates)
                    .accessibilityLabel("Plate calculator")
                    .accessibilityHint("Opens the plate calculator for this set")
            }
            if presentation.showsWeightIncrements {
                accessoryButton("−\(stepLabel(presentation.weightIncrement))") {
                    onAdjustWeight(-presentation.weightIncrement)
                }
                .accessibilityLabel("Decrease weight by \(stepLabel(presentation.weightIncrement))")
                accessoryButton("+\(stepLabel(presentation.weightIncrement))") {
                    onAdjustWeight(presentation.weightIncrement)
                }
                .accessibilityLabel("Increase weight by \(stepLabel(presentation.weightIncrement))")
            }
            if presentation.showsEffort {
                accessoryButton(presentation.effortLabel, action: onEffort)
                    .accessibilityLabel(presentation.effortLabel)
                    .accessibilityHint("Shows or hides the effort picker")
            }
            if presentation.showsRepIncrements {
                accessoryButton("−1") { onAdjustReps(-1) }
                    .accessibilityLabel("Decrease reps by 1")
                accessoryButton("+1") { onAdjustReps(1) }
                    .accessibilityLabel("Increase reps by 1")
            }
            Spacer(minLength: CarbideSpacing.xs)
            if presentation.showsNext {
                accessoryButton("Next", action: onNext)
                    .accessibilityLabel("Next")
                    .accessibilityHint("Moves focus to Reps")
            }
            if presentation.showsLogSet {
                accessoryButton("Log set", action: onLogSet)
                    .accessibilityLabel("Log set")
                    .accessibilityHint("Logs the current set")
            }
        }
    }

    private func accessoryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .carbideCaption()
                .fontWeight(.semibold)
                .foregroundStyle(FitlogPalette.primaryText)
                .carbideTapTarget()
        }
        .buttonStyle(.plain)
        .carbideKeyboardToolbarTextButton()
    }

    private func stepLabel(_ value: Double) -> String {
        WeightStoreConversion.formatPlateDisplay(value)
    }
}

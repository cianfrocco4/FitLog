//
//  WorkoutFocusedExerciseNavBar.swift
//  FitLog
//
//  Prev / next controls for focused single-exercise logging.
//

import SwiftUI

struct WorkoutFocusedExerciseNavBar: View {
    let exerciseTitle: String
    let positionLabel: String
    var statusCaption: String? = nil
    let canGoPrevious: Bool
    let canGoNext: Bool
    let onPrevious: () -> Void
    let onNext: () -> Void

    var body: some View {
        HStack(spacing: CarbideSpacing.sm) {
            Button(action: onPrevious) {
                Label("Previous", systemImage: "chevron.left")
                    .labelStyle(.iconOnly)
                    .carbideRowTitle()
                    .carbideTapTarget()
            }
            .buttonStyle(.plain)
            .foregroundStyle(canGoPrevious ? .primary : .tertiary)
            .disabled(!canGoPrevious)
            .accessibilityLabel("Previous exercise")
            .accessibilityHint(WorkoutFocusedExerciseNavAccessibility.previousHint(canGoPrevious: canGoPrevious))

            focusedExerciseTitleBlock

            Button(action: onNext) {
                Label("Next", systemImage: "chevron.right")
                    .labelStyle(.iconOnly)
                    .carbideRowTitle()
                    .carbideTapTarget()
            }
            .buttonStyle(.plain)
            .foregroundStyle(canGoNext ? .primary : .tertiary)
            .disabled(!canGoNext)
            .accessibilityLabel("Next exercise")
            .accessibilityHint(WorkoutFocusedExerciseNavAccessibility.nextHint(canGoNext: canGoNext))
        }
        .padding(.horizontal, CarbideSpacing.screenHorizontalMargin)
        .padding(.vertical, CarbideSpacing.pillVerticalPadding)
        .background(.bar)
    }

    @ViewBuilder
    private var focusedExerciseTitleBlock: some View {
        let caption = statusCaption?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if caption.isEmpty {
            focusedExerciseTitleStack(caption: "")
        } else {
            focusedExerciseTitleStack(caption: caption)
                .accessibilityIdentifier(FitLogA11yID.activeWorkoutExerciseSkipReason)
        }
    }

    private func focusedExerciseTitleStack(caption: String) -> some View {
        VStack(spacing: 2) {
            Text(exerciseTitle)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(positionLabel)
                .font(.caption2)
                .foregroundStyle(.secondary)
            if !caption.isEmpty {
                Text(caption)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(FitlogPalette.caution)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            WorkoutFocusedExerciseNavAccessibility.currentExerciseAccessibilityLabel(
                exerciseTitle: exerciseTitle,
                positionLabel: positionLabel,
                statusCaption: caption
            )
        )
    }
}

//
//  ExerciseSkipReasonSheet.swift
//  FitLog
//
//  1-tap skip / early-end reasons during an active workout.
//

import SwiftUI

struct ExerciseSkipReasonPresentation: Identifiable, Equatable {
    let id: UUID
    var exerciseIndex: Int
    var exerciseName: String
    var endedEarly: Bool
}

struct ExerciseSkipReasonSheet: View {
    let presentation: ExerciseSkipReasonPresentation
    var onSelect: (ExerciseSkipReason) -> Void
    var onSkipWithoutReason: () -> Void
    var onAddOrUpdateLimitation: () -> Void
    var onCancel: () -> Void

    @State private var selectedPain = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: CarbideSpacing.md) {
                    Text(presentation.exerciseName)
                        .carbideSectionHeader()
                        .foregroundStyle(FitlogPalette.primaryText)

                    Text(ExerciseSkipReasonCopy.sheetDetail)
                        .font(.subheadline)
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)

                    if selectedPain {
                        painFollowUp
                    } else {
                        reasonChips
                    }

                    Text(ExerciseSkipReasonCopy.disclaimer)
                        .font(.footnote)
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(ExerciseSkipReasonCopy.disclaimer)
                }
                .padding(CarbideSpacing.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(FitlogPalette.canvas)
            .navigationTitle(ExerciseSkipReasonCopy.sheetTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                        .carbideToolbarTextButton()
                        .accessibilityHint("Keeps this exercise open")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(FitlogPalette.canvas)
        .accessibilityIdentifier(FitLogA11yID.exerciseSkipReasonSheet)
    }

    private var reasonChips: some View {
        VStack(spacing: 10) {
            ForEach(ExerciseSkipReason.allCases) { reason in
                LimitationChoiceChip(
                    title: reason.displayTitle,
                    isSelected: false,
                    accessibilityHintText: reason.accessibilityHint
                ) {
                    if reason == .painLimitation {
                        selectedPain = true
                        onSelect(reason)
                    } else {
                        onSelect(reason)
                    }
                }
            }

            Button(ExerciseSkipReasonCopy.continueWithoutReason, action: onSkipWithoutReason)
                .carbideBody()
                .foregroundStyle(FitlogPalette.secondaryText)
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityLabel(ExerciseSkipReasonCopy.continueWithoutReason)
                .accessibilityHint("Marks the exercise done without saving a reason")
                .accessibilityAddTraits(.isButton)
        }
    }

    private var painFollowUp: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.sm) {
            Text(ExerciseSkipReasonCopy.painFollowUpDetail)
                .carbideBody()
                .foregroundStyle(FitlogPalette.primaryText)
                .fixedSize(horizontal: false, vertical: true)

            Button(ExerciseSkipReasonCopy.addOrUpdateLimitation, action: onAddOrUpdateLimitation)
                .buttonStyle(.carbideProminent)
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityLabel(ExerciseSkipReasonCopy.addOrUpdateLimitation)
                .accessibilityHint("Opens Training Limitations")
                .accessibilityAddTraits(.isButton)

            Button(ExerciseSkipReasonCopy.done, action: onSkipWithoutReason)
                .carbideRowTitle()
                .foregroundStyle(FitlogPalette.accent)
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityLabel(ExerciseSkipReasonCopy.done)
                .accessibilityHint("Continues the workout")
                .accessibilityAddTraits(.isButton)
        }
    }
}

#if DEBUG
#Preview("Skip reasons") {
    ExerciseSkipReasonSheet(
        presentation: ExerciseSkipReasonPresentation(
            id: UUID(),
            exerciseIndex: 0,
            exerciseName: "Bench Press",
            endedEarly: true
        ),
        onSelect: { _ in },
        onSkipWithoutReason: {},
        onAddOrUpdateLimitation: {},
        onCancel: {}
    )
}
#endif

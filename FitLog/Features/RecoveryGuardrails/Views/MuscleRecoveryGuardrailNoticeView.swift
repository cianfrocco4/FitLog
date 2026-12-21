//
//  MuscleRecoveryGuardrailNoticeView.swift
//  FitLog
//
//  Compact Robinhood hairline advisory. Hidden on `.clear`. Never blocks Start.
//

import SwiftUI

struct MuscleRecoveryGuardrailNoticeView: View {
    let presentation: MuscleRecoveryGuardrailNoticePresentation
    var onSwap: (() -> Void)? = nil

    var body: some View {
        if presentation.isVisible {
            VStack(alignment: .leading, spacing: 0) {
                hairline
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(presentation.severityLabel)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(severityColor)
                        Text(presentation.headline)
                            .font(.subheadline)
                            .foregroundStyle(FitlogPalette.primaryText)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(presentation.why)
                            .font(.caption)
                            .foregroundStyle(FitlogPalette.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    if presentation.showsSwapAction, let swapTitle = presentation.swapTitle, let onSwap {
                        Button(action: onSwap) {
                            Text(swapTitle)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(FitlogPalette.accent)
                                .multilineTextAlignment(.trailing)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(swapTitle)
                        .accessibilityHint("Updates this day to the fresher in-program template")
                        .accessibilityAddTraits(.isButton)
                    }
                }
                .padding(.vertical, 10)
                hairline
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(presentation.accessibilityLabel)
            .accessibilityHint(presentation.accessibilityHint)
            .sensoryFeedback(.selection, trigger: presentation.swapWorkoutId)
        }
    }

    private var hairline: some View {
        Rectangle()
            .fill(FitlogPalette.cardBorder)
            .frame(height: 1)
            .accessibilityHidden(true)
    }

    private var severityColor: Color {
        switch presentation.severity {
        case .clear:
            return FitlogPalette.secondaryText
        case .caution:
            return FitlogPalette.caution
        case .highFatigue, .recoveryConflict:
            return FitlogPalette.caution
        }
    }
}

#Preview("Caution with swap") {
    MuscleRecoveryGuardrailNoticeView(
        presentation: MuscleRecoveryGuardrailNoticePresentation(
            isVisible: true,
            severity: .caution,
            severityLabel: "Recovery caution",
            headline: "Push Day is trainable, with a few muscles still recovering.",
            why: "Chest still recovering from recent work.",
            swapTitle: "Swap to Legs Day",
            swapWorkoutId: UUID(),
            swapWorkoutName: "Legs Day",
            isBlocking: false,
            accessibilityLabel: "Recovery caution. Push Day is trainable.",
            accessibilityHint: "Advisory only. You can still start this workout."
        ),
        onSwap: {}
    )
    .padding(.horizontal, 16)
    .background(FitlogPalette.canvas)
}

#Preview("High fatigue Dark") {
    MuscleRecoveryGuardrailNoticeView(
        presentation: MuscleRecoveryGuardrailNoticePresentation(
            isVisible: true,
            severity: .highFatigue,
            severityLabel: "High fatigue",
            headline: "Push Day targets muscles that were trained heavily and are still fatigued.",
            why: "Chest needs more recovery time.",
            swapTitle: nil,
            swapWorkoutId: nil,
            swapWorkoutName: nil,
            isBlocking: false,
            accessibilityLabel: "High fatigue. Push Day targets muscles that were trained heavily.",
            accessibilityHint: "Advisory only. You can still start this workout."
        )
    )
    .padding(.horizontal, 16)
    .background(FitlogPalette.canvas)
    .preferredColorScheme(.dark)
}

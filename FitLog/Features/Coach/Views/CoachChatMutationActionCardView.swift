//
//  CoachChatMutationActionCardView.swift
//  FitLog
//
//  v1.3 confirmation-gated Coach mutation cards: Before → After, Apply, Undo.
//

import SwiftUI

struct CoachChatMutationActionCardView: View {
    let card: ValidatedCoachActionCard
    let canUndo: Bool
    var limitationBadge: LimitationBadgeModel? = nil
    let onApply: () -> Void
    let onUndo: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            Label(card.title, systemImage: iconName)
                .font(.subheadline.weight(.semibold))
                .accessibilityAddTraits(.isHeader)

            if let diffText = CoachActionCardRouter.compactDiffText(for: card) {
                Text(diffText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .accessibilityLabel("Change preview, \(diffText)")
            } else if let diff = card.diff {
                Text("\(diff.beforeSummary) → \(diff.afterSummary)")
                    .font(.caption.weight(.semibold))
                    .accessibilityLabel("Change preview, \(diff.beforeSummary) to \(diff.afterSummary)")
            }

            if !detailText.isEmpty {
                Text(detailText)
                    .carbideCaption()
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            if let limitationBadge {
                LimitationBadge(model: limitationBadge)
            }

            footer
        }
        .padding(CarbideSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: CarbideRadius.cardCompact, style: .continuous)
                .fill(Color.accentColor.opacity(0.08))
        )
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var footer: some View {
        switch card.state {
        case .ready:
            Button("Apply", action: onApply)
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .accessibilityLabel("Apply")
                .accessibilityHint("Confirm and apply this training change")
                .accessibilityAddTraits(.isButton)
        case .disabled(let reason):
            VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
                Button("Apply", action: {})
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(true)
                    .accessibilityLabel("Apply")
                    .accessibilityHint(reason)
                    .accessibilityAddTraits(.isButton)
                Text(reason)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(reason)
            }
        case .applied:
            HStack(spacing: CarbideSpacing.sm) {
                Label("Applied", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FitlogPalette.success)
                    .accessibilityLabel("Applied")
                Button("Undo", action: onUndo)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!canUndo)
                    .accessibilityLabel("Undo")
                    .accessibilityHint(canUndo ? "Restore the workout to before this change" : "Undo the latest applied change first")
                    .accessibilityAddTraits(.isButton)
            }
        case .undone:
            HStack(spacing: CarbideSpacing.sm) {
                Text("Undone")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Undone")
                Button("Apply", action: onApply)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .accessibilityLabel("Apply")
                    .accessibilityHint("Confirm and apply this training change again")
                    .accessibilityAddTraits(.isButton)
            }
        }
    }

    private var detailText: String {
        let detail = card.detail.trimmingCharacters(in: .whitespacesAndNewlines)
        if !detail.isEmpty { return detail }
        if case .applySessionAdjustment(let payload) = card.payload {
            return payload.reason
        }
        return ""
    }

    private var iconName: String {
        switch card.payload {
        case .swapExercise: return "arrow.triangle.2.circlepath"
        case .editMesocycleDay: return "calendar.badge.clock"
        case .applySessionAdjustment: return "slider.horizontal.3"
        case .navigation: return "arrow.up.forward.square"
        }
    }
}

#Preview("Ready swap") {
    CoachChatMutationActionCardView(
        card: previewCard(state: .ready),
        canUndo: false,
        onApply: {},
        onUndo: {}
    )
    .padding()
}

#Preview("Disabled") {
    CoachChatMutationActionCardView(
        card: previewCard(state: .disabled(reason: "Start a workout to apply")),
        canUndo: false,
        onApply: {},
        onUndo: {}
    )
    .padding()
    .preferredColorScheme(.dark)
}

#Preview("Applied") {
    CoachChatMutationActionCardView(
        card: previewCard(state: .applied),
        canUndo: true,
        onApply: {},
        onUndo: {}
    )
    .padding()
}

#Preview("Undone") {
    CoachChatMutationActionCardView(
        card: previewCard(state: .undone),
        canUndo: false,
        onApply: {},
        onUndo: {}
    )
    .padding()
    .environment(\.dynamicTypeSize, .accessibility2)
}

private func previewCard(state: CoachActionCardState) -> ValidatedCoachActionCard {
    ValidatedCoachActionCard(
        id: UUID(),
        schemaVersion: 1,
        title: "Ease bench load",
        detail: "Last set RPE ran high, so drop the working weight.",
        payload: .applySessionAdjustment(
            ApplySessionAdjustmentPayload(
                exerciseId: UUID(),
                targetWeightLb: 165,
                targetReps: 8,
                targetSets: 2,
                reason: "Last set RPE ran high"
            )
        ),
        diff: CoachActionDiff(
            beforeSummary: "185 lb × 8 (3 sets)",
            afterSummary: "165 lb × 8 (2 sets)",
            compactPill: "185 lb × 8 (3 sets) → 165 lb × 8 (2 sets)"
        ),
        state: state,
        applyToTemplate: false
    )
}

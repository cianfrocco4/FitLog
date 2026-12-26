//
//  CoachChatActionCardView.swift
//  FitLog
//
//  Confirmation-gated action cards under assistant messages.
//

import SwiftUI

struct CoachChatActionCardView: View {
    let action: CoachChatAction
    let onApply: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            Label(action.title, systemImage: iconName)
                .font(.subheadline.weight(.semibold))

            if let detail = action.detail, !detail.isEmpty {
                Text(detail)
                    .carbideCaption()
                    .foregroundStyle(.secondary)
            }

            if action.isApplied {
                Label("Applied", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FitlogPalette.success)
                    .accessibilityLabel("Applied")
            } else {
                Button("Apply", action: onApply)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .accessibilityLabel("Apply")
                    .accessibilityHint("Confirm and apply this suggestion")
                    .accessibilityAddTraits(.isButton)
            }
        }
        .padding(CarbideSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: CarbideRadius.cardCompact, style: .continuous)
                .fill(Color.accentColor.opacity(0.08))
        )
        .accessibilityElement(children: .combine)
    }

    private var iconName: String {
        switch action.kind {
        case .openProgramBuilder: return "calendar.badge.clock"
        case .openPlanTab: return "calendar"
        case .openHomeTab: return "house"
        }
    }
}

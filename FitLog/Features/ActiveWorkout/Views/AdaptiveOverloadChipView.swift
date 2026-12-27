//
//  AdaptiveOverloadChipView.swift
//  FitLog
//
//  Compact adaptive-overload chip for the focused exercise. One tap prefills
//  the inline draft; a rationale popover stays optional so the log row stays put.
//

import SwiftUI

struct AdaptiveOverloadChipView: View {
    let model: AdaptiveOverloadChipModel
    let onApply: () -> Void

    @State private var showRationale = false
    @State private var applyTick = 0

    var body: some View {
        HStack(spacing: CarbideSpacing.xs) {
            Button {
                applyTick += 1
                onApply()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: iconName)
                        .imageScale(.small)
                        .foregroundStyle(iconColor)
                    Text(model.title)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(iconColor.opacity(0.10), in: Capsule())
                .overlay(Capsule().strokeBorder(iconColor.opacity(0.22), lineWidth: 0.5))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(model.accessibilityLabel)
            .accessibilityHint(model.accessibilityHint)
            .accessibilityAddTraits(.isButton)

            Button {
                showRationale = true
            } label: {
                Image(systemName: "info.circle")
                    .carbideCaption()
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 28, minHeight: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Why this adaptive target")
            .accessibilityHint("Shows the rationale for this suggestion")
            .popover(isPresented: $showRationale) {
                AdaptiveOverloadRationalePopover(model: model) {
                    showRationale = false
                    onApply()
                }
                .presentationCompactAdaptation(.popover)
            }

            Spacer(minLength: 0)
        }
        .sensoryFeedback(.selection, trigger: applyTick)
    }

    private var iconName: String {
        switch model.kind {
        case .increaseLoad, .increaseReps:
            return "arrow.up.right.circle.fill"
        case .holdOrReduce:
            return "equal.circle.fill"
        case .deload, .proactiveDeload:
            return "arrow.down.right.circle.fill"
        case .techniqueReset:
            return "arrow.counterclockwise.circle.fill"
        case .maintain:
            return "circle.fill"
        }
    }

    private var iconColor: Color {
        switch model.kind {
        case .increaseLoad, .increaseReps:
            return Color.accentColor
        case .holdOrReduce:
            return FitlogPalette.caution
        case .deload, .proactiveDeload, .techniqueReset:
            return Color.orange
        case .maintain:
            return Color.secondary
        }
    }
}

private struct AdaptiveOverloadRationalePopover: View {
    let model: AdaptiveOverloadChipModel
    let onApply: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(model.headline)
                .font(.subheadline.weight(.semibold))
            ForEach(model.rationaleLines, id: \.self) { line in
                Text(line)
                    .carbideCaption()
                    .foregroundStyle(.secondary)
            }
            Text(ReadinessDailyPlanAdjustment.medicalFooter)
                .font(.caption2)
                .foregroundStyle(.tertiary)
            Button("Apply to next set", action: onApply)
                .buttonStyle(.borderedProminent)
                .accessibilityLabel("Apply adaptive target to next set")
                .accessibilityHint("Prefills weight and reps from this suggestion")
        }
        .padding(14)
        .frame(minWidth: 220, alignment: .leading)
    }
}

#Preview("Increase load") {
    AdaptiveOverloadChipView(
        model: AdaptiveOverloadChipModel(
            kind: .increaseLoad,
            title: "Add load · 140 lb × 8",
            detail: "Ready to add load and reset reps.",
            headline: "Ready to add load and reset reps.",
            rationaleLines: ["Hit top of rep range"],
            targetWeightLb: 140,
            targetReps: 8,
            displayWeight: 140,
            unitLabel: "lb",
            accessibilityLabel: "Add load",
            accessibilityHint: "Prefills the next set"
        ),
        onApply: {}
    )
    .padding()
}

#Preview("Deload dark") {
    AdaptiveOverloadChipView(
        model: AdaptiveOverloadChipModel(
            kind: .deload,
            title: "Deload · 120 lb × 8",
            detail: "Scheduled deload — lighter load, fewer sets.",
            headline: "Scheduled deload — lighter load, fewer sets.",
            rationaleLines: ["Block deload week"],
            targetWeightLb: 120,
            targetReps: 8,
            displayWeight: 120,
            unitLabel: "lb",
            accessibilityLabel: "Deload",
            accessibilityHint: "Prefills the next set"
        ),
        onApply: {}
    )
    .padding()
    .preferredColorScheme(.dark)
}

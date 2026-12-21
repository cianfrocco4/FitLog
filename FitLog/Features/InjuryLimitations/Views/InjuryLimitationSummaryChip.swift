//
//  InjuryLimitationSummaryChip.swift
//  FitLog
//
//  Compact active-limitations chip with a quick link to edit.
//

import SwiftUI

struct InjuryLimitationSummaryChip: View {
    let text: String
    var onEdit: () -> Void

    var body: some View {
        if !text.isEmpty {
            Button(action: onEdit) {
                HStack(spacing: 8) {
                    Image(systemName: "figure.flexibility")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                    Text(text)
                        .font(.caption.weight(.semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 4)
                    Text("Edit")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(FitlogPalette.primaryText)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(FitlogPalette.subtleFill, in: Capsule(style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Active limitations: \(text)")
            .accessibilityHint(InjuryLimitationCopy.chipHint)
            .accessibilityAddTraits(.isButton)
        }
    }
}

#if DEBUG
#Preview("Active chip") {
    InjuryLimitationSummaryChip(text: "Shoulder (avoid), Knee (lighten)", onEdit: {})
        .padding()
        .background(FitlogPalette.canvas)
}

#Preview("Active chip dark") {
    InjuryLimitationSummaryChip(text: "Lower back (avoid)", onEdit: {})
        .padding()
        .background(FitlogPalette.canvas)
        .preferredColorScheme(.dark)
}
#endif

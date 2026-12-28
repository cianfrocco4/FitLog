//
//  InSessionCoachActionCardView.swift
//  FitLog
//
//  Calm 1-tap Apply card for a mid-workout Coach suggestion.
//

import SwiftUI

struct InSessionCoachActionCardView: View {
    let summary: String
    var impactLine: String? = nil
    let isApplied: Bool
    let onApply: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            Text(summary)
                .carbideBody()
                .foregroundStyle(FitlogPalette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            if let impactLine, !impactLine.isEmpty {
                Text(impactLine)
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(impactLine)
            }

            if isApplied {
                Text("Applied ✓")
                    .carbideRowTitle()
                    .foregroundStyle(FitlogPalette.primaryText)
                    .carbideTapTarget()
                    .accessibilityLabel("Applied")
                    .accessibilityAddTraits(.isStaticText)
            } else {
                Button(action: onApply) {
                    Text("Apply")
                        .carbideRowTitle()
                        .foregroundStyle(FitlogPalette.obsidian)
                        .padding(.horizontal, CarbideSpacing.md)
                        .carbideTapTarget()
                }
                .buttonStyle(.carbideProminent)
                .accessibilityLabel("Apply")
                .accessibilityHint("Applies this Coach suggestion to the current exercise")
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier(FitLogA11yID.inSessionCoachApply)
            }
        }
        .padding(CarbideSpacing.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: CarbideRadius.cardCompact, style: .continuous)
                .fill(FitlogPalette.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: CarbideRadius.cardCompact, style: .continuous)
                .strokeBorder(FitlogPalette.cardBorder, lineWidth: CarbideSpacing.hairlineDividerHeight)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(FitLogA11yID.inSessionCoachActionCard)
    }
}

#Preview("Ready") {
    InSessionCoachActionCardView(
        summary: "Swap to Dumbbell Bench Press · 3×8",
        isApplied: false,
        onApply: {}
    )
    .padding()
    .carbideScreen()
}

#Preview("Applied dark") {
    InSessionCoachActionCardView(
        summary: "Adjust remaining sets to 175 lb × 8",
        isApplied: true,
        onApply: {}
    )
    .padding()
    .carbideScreen()
    .preferredColorScheme(.dark)
}

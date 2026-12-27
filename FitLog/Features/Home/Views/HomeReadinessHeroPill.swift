//
//  HomeReadinessHeroPill.swift
//  FitLog
//
//  Quiet graphite/hairline disclosure for Home readiness. The pill is the
//  tap target; the hero subtitle stays workout copy only.
//

import SwiftUI

struct HomeReadinessHeroPill: View {
    let presentation: HomeReadinessHeroPillPresentation
    var accessibilityHintText: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: CarbideSpacing.xs) {
                Circle()
                    .fill(dotColor)
                    .frame(width: CarbideSpacing.xs, height: CarbideSpacing.xs)
                    .accessibilityHidden(true)
                Text(presentation.label)
                    .font(CarbideTypography.caption.weight(.semibold))
                    .foregroundStyle(FitlogPalette.primaryText)
                if let score = presentation.score {
                    Text("·")
                        .font(CarbideTypography.caption.weight(.semibold))
                        .foregroundStyle(FitlogPalette.primaryText)
                    Text("\(score)")
                        .font(CarbideTypography.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(FitlogPalette.primaryText)
                }
                Image(systemName: "chevron.right")
                    .font(CarbideTypography.caption.weight(.semibold))
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
            .padding(.vertical, CarbideSpacing.pillVerticalPadding)
            .background(FitlogPalette.card, in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(
                        FitlogPalette.hairline,
                        lineWidth: CarbideSpacing.hairlineDividerHeight
                    )
            }
            .carbideTapTarget()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(presentation.accessibilityLabel)
        .accessibilityHint(accessibilityHintText)
        .accessibilityIdentifier(FitLogA11yID.homeReadinessHero)
        .accessibilityAddTraits(.isButton)
    }

    private var dotColor: Color {
        switch presentation.dotTier {
        case .ready:
            return FitlogPalette.success
        case .moderate:
            return FitlogPalette.caution
        case .recover:
            return FitlogPalette.destructive
        case .neutral:
            return FitlogPalette.secondaryText
        }
    }
}

#if DEBUG
#Preview("Moderate pill dark") {
    HomeReadinessHeroPill(
        presentation: HomeReadinessHeroPillPresentation(
            label: "Moderate",
            score: 60,
            dotTier: .moderate
        ),
        accessibilityHintText: "Opens readiness details and how your score is calculated",
        action: {}
    )
    .padding()
    .background(FitlogPalette.canvas)
    .preferredColorScheme(.dark)
}

#Preview("Ready pill light") {
    HomeReadinessHeroPill(
        presentation: HomeReadinessHeroPillPresentation(
            label: "Ready to push",
            score: 84,
            dotTier: .ready
        ),
        accessibilityHintText: "Opens readiness details and how your score is calculated",
        action: {}
    )
    .padding()
    .background(FitlogPalette.canvas)
    .preferredColorScheme(.light)
}

#Preview("Fallback pill") {
    HomeReadinessHeroPill(
        presentation: HomeReadinessHeroPillPresentation(
            label: "Readiness",
            score: nil,
            dotTier: .neutral
        ),
        accessibilityHintText: "Opens readiness details and how your score is calculated",
        action: {}
    )
    .padding()
    .background(FitlogPalette.canvas)
}
#endif

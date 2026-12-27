//
//  HomePremiumCardView.swift
//  FitLog
//
//  Compact header upgrade entry for Home and Plan. Hidden by the caller when subscribed.
//

import SwiftUI

/// Compact Premium control for the Home and Plan bars. Hidden by the caller when subscribed.
struct PremiumUpgradeHeaderButton: View {
    var title: String? = PaywallUpgradeCopy.headerTitle
    var accessibilityIdentifier: String = FitLogA11yID.homePremiumUpgrade
    var showsTrialOffer: Bool = false
    var action: () -> Void

    @State private var hapticTick = 0

    var body: some View {
        Button {
            hapticTick += 1
            action()
        } label: {
            Group {
                if let title {
                    Label(title, systemImage: "sparkles")
                        .font(.subheadline.weight(.semibold))
                        .labelStyle(.titleAndIcon)
                        .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
                        .padding(.vertical, CarbideSpacing.pillVerticalPadding)
                } else {
                    Image(systemName: "sparkles")
                        .font(.body.weight(.semibold))
                        .padding(CarbideSpacing.xs)
                }
            }
            .carbideTapTarget()
        }
        .buttonStyle(.plain)
        .foregroundStyle(FitlogPalette.obsidian)
        .background(FitlogPalette.ice, in: Capsule())
        .accessibilityLabel(
            showsTrialOffer
                ? PaywallUpgradeCopy.headerTrialAccessibilityLabel
                : PaywallUpgradeCopy.headerAccessibilityLabel
        )
        .accessibilityHint(
            showsTrialOffer
                ? PaywallUpgradeCopy.headerTrialHint
                : PaywallUpgradeCopy.headerHint
        )
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(accessibilityIdentifier)
        .sensoryFeedback(.selection, trigger: hapticTick)
    }
}

#Preview("Header button") {
    PremiumUpgradeHeaderButton(action: {})
        .padding(CarbideSpacing.md)
        .carbideScreen()
        .preferredColorScheme(.dark)
}

#Preview("Header trial button") {
    PremiumUpgradeHeaderButton(
        title: PaywallUpgradeCopy.headerTrialTitle,
        showsTrialOffer: true,
        action: {}
    )
    .padding(CarbideSpacing.md)
    .carbideScreen()
}

#Preview("Header trial button dark") {
    PremiumUpgradeHeaderButton(
        title: PaywallUpgradeCopy.headerTrialTitle,
        showsTrialOffer: true,
        action: {}
    )
    .padding(CarbideSpacing.md)
    .carbideScreen()
    .preferredColorScheme(.dark)
}

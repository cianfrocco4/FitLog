//
//  HomePremiumCardView.swift
//  FitLog
//
//  Dismissible Home teaser plus the compact header upgrade entry.
//  Neither blocks workout logging. Subscribers do not see either control.
//

import SwiftUI

struct HomePremiumCardView: View {
    var onSeePremium: () -> Void
    var onRemindLater: () -> Void
    var onDismiss: () -> Void

    @State private var hapticTick = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Label(PaywallUpgradeCopy.homeCardTitle, systemImage: "sparkles")
                        .font(.headline)
                        .foregroundStyle(FitlogPalette.primaryText)
                        .accessibilityAddTraits(.isHeader)
                    Text(PaywallUpgradeCopy.homeCardBody)
                        .font(.subheadline)
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Button(action: {
                    hapticTick += 1
                    onDismiss()
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(FitlogPalette.secondaryText)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(PaywallUpgradeCopy.dismissLabel)
                .accessibilityHint(PaywallUpgradeCopy.dismissHint)
            }

            HStack(spacing: 12) {
                Button {
                    hapticTick += 1
                    onSeePremium()
                } label: {
                    Text(PaywallUpgradeCopy.upgradeButton)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.carbideProminent)
                .accessibilityHint("Shows subscription options")

                Button(PaywallUpgradeCopy.remindLater) {
                    hapticTick += 1
                    onRemindLater()
                }
                .buttonStyle(.bordered)
                .tint(FitlogPalette.accent)
                .accessibilityHint("Hides this card for two weeks")
            }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(FitlogPalette.hairline)
                .frame(height: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(FitLogA11yID.homePremiumCard)
        .sensoryFeedback(.selection, trigger: hapticTick)
    }
}

/// Compact Premium control for the Home and Plan bars. Hidden by the caller when subscribed.
struct PremiumUpgradeHeaderButton: View {
    var title: String? = PaywallUpgradeCopy.headerTitle
    var accessibilityIdentifier: String = FitLogA11yID.homePremiumUpgrade
    var action: () -> Void

    @State private var hapticTick = 0

    var body: some View {
        Button {
            hapticTick += 1
            action()
        } label: {
            if let title {
                Label(title, systemImage: "sparkles")
                    .font(.subheadline.weight(.semibold))
                    .labelStyle(.titleAndIcon)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
            } else {
                Image(systemName: "sparkles")
                    .font(.body.weight(.semibold))
                    .padding(8)
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(FitlogPalette.obsidian)
        .background(FitlogPalette.ice, in: Capsule())
        .accessibilityLabel(PaywallUpgradeCopy.headerAccessibilityLabel)
        .accessibilityHint(PaywallUpgradeCopy.headerHint)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(accessibilityIdentifier)
        .sensoryFeedback(.selection, trigger: hapticTick)
    }
}

#Preview("Home card") {
    HomePremiumCardView(onSeePremium: {}, onRemindLater: {}, onDismiss: {})
        .padding()
        .carbideScreen()
}

#Preview("Home card dark") {
    HomePremiumCardView(onSeePremium: {}, onRemindLater: {}, onDismiss: {})
        .padding()
        .carbideScreen()
        .preferredColorScheme(.dark)
}

#Preview("Header button") {
    PremiumUpgradeHeaderButton(action: {})
        .padding()
        .carbideScreen()
        .preferredColorScheme(.dark)
}

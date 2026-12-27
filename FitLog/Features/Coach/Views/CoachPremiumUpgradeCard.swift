//
//  CoachPremiumUpgradeCard.swift
//  FitLog
//
//  Non-blocking Coach upgrade entry. Snooze and dismiss never hide the local tip.
//

import SwiftUI

struct CoachPremiumUpgradeCard: View {
    var onSeePremium: () -> Void
    var onRemindLater: () -> Void
    var onDismiss: () -> Void

    @State private var hapticTick = 0

    var body: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.sm) {
            HStack(alignment: .top) {
                Label("Go deeper with Premium", systemImage: "sparkles")
                    .carbideSectionHeader()
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: CarbideSpacing.xs)
                Button(action: {
                    hapticTick += 1
                    onDismiss()
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss Premium card")
                .accessibilityHint("Hides this card permanently")
            }

            VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
                ForEach(PremiumFeature.paywallHighlights) { feature in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(feature.displayTitle)
                            .font(.subheadline.weight(.semibold))
                        Text(feature.paywallBullet)
                            .carbideCaption()
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(feature.displayTitle). \(feature.paywallBullet)")
                }
            }

            HStack(spacing: CarbideSpacing.sm) {
                Button("See Premium") {
                    hapticTick += 1
                    onSeePremium()
                }
                .buttonStyle(.borderedProminent)
                .accessibilityHint("Shows subscription options")

                Button("Remind me later") {
                    hapticTick += 1
                    onRemindLater()
                }
                .buttonStyle(.bordered)
                .accessibilityHint("Hides this card for two weeks")
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: CarbideRadius.card, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(FitLogA11yID.coachPremiumUpgrade)
        .sensoryFeedback(.selection, trigger: hapticTick)
    }
}

#Preview("Upgrade card") {
    CoachPremiumUpgradeCard(onSeePremium: {}, onRemindLater: {}, onDismiss: {})
        .padding()
}

#Preview("Upgrade card dark") {
    CoachPremiumUpgradeCard(onSeePremium: {}, onRemindLater: {}, onDismiss: {})
        .padding()
        .preferredColorScheme(.dark)
}

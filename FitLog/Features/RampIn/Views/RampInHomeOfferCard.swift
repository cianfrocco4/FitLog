//
//  RampInHomeOfferCard.swift
//  FitLog
//
//  Gentle, dismissible ≥14-day inactivity offer. Never blocks workout start.
//

import SwiftUI

struct RampInHomeOfferCard: View {
    var onEnable: () -> Void
    var onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.sm) {
            Text(RampInCopy.offerTitle)
                .carbideRowTitle()
                .foregroundStyle(FitlogPalette.primaryText)
            Text(RampInCopy.offerBody)
                .carbideCaption()
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text(RampInCopy.subtitle)
                .carbideCaption()
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: CarbideSpacing.sm) {
                Button(RampInCopy.offerEnable, action: onEnable)
                    .buttonStyle(.carbideProminent)
                    .carbideTapTarget()
                    .accessibilityLabel(RampInCopy.offerEnable)
                    .accessibilityHint("Turns on Ramp-in for 3 sessions")
                    .accessibilityIdentifier(FitLogA11yID.rampInOfferEnable)
                Button(RampInCopy.offerDismiss, action: onDismiss)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .carbideTapTarget()
                    .accessibilityLabel(RampInCopy.offerDismiss)
                    .accessibilityHint("Dismisses this Ramp-in offer")
                    .accessibilityIdentifier(FitLogA11yID.rampInOfferDismiss)
            }
        }
        .padding(CarbideSpacing.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .carbideCardChrome()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(FitLogA11yID.rampInHomeOffer)
    }
}

struct RampInHomeActiveCard: View {
    let progressLine: String
    var onTurnOff: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: CarbideSpacing.sm) {
            VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
                Text(RampInCopy.featureTitle)
                    .carbideRowTitle()
                    .foregroundStyle(FitlogPalette.primaryText)
                Text(progressLine)
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.secondaryText)
            }
            Spacer(minLength: CarbideSpacing.xs)
            Button(RampInCopy.turnOff, action: onTurnOff)
                .foregroundStyle(FitlogPalette.accent)
                .carbideTapTarget()
                .accessibilityLabel("Turn off Ramp-in")
                .accessibilityIdentifier(FitLogA11yID.rampInTurnOff)
        }
        .padding(CarbideSpacing.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .carbideCardChrome()
        .accessibilityIdentifier(FitLogA11yID.rampInHomeActive)
    }
}

#if DEBUG
#Preview("Ramp-in offer") {
    RampInHomeOfferCard(onEnable: {}, onDismiss: {})
        .padding()
}

#Preview("Ramp-in active dark") {
    RampInHomeActiveCard(progressLine: "Session 2 of 3 · 2 sessions left", onTurnOff: {})
        .padding()
        .preferredColorScheme(.dark)
}
#endif

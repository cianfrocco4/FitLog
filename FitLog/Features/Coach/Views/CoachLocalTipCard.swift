//
//  CoachLocalTipCard.swift
//  FitLog
//
//  Free Coach tab tip. Single hairline section; stays visible when the Premium upgrade card is snoozed.
//

import SwiftUI

struct CoachLocalTipCard: View {
    let tip: CoachLocalTip

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(FitlogPalette.cardBorder)
                .frame(height: 1)

            VStack(alignment: .leading, spacing: 8) {
                Text("TODAY'S TIP")
                    .font(.caption.weight(.semibold))
                    .tracking(1.1)
                    .foregroundStyle(FitlogPalette.secondaryText)
                Label(tip.title, systemImage: tip.systemImage)
                    .font(.headline)
                    .foregroundStyle(FitlogPalette.primaryText)
                    .accessibilityAddTraits(.isHeader)

                Text(tip.message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(CoachLocalTip.guidanceCaption)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .accessibilityIdentifier(FitLogA11yID.coachLocalTipCaption)
            }
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)

            Rectangle()
                .fill(FitlogPalette.cardBorder)
                .frame(height: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(FitLogA11yID.coachLocalTip)
    }
}

#Preview("Local tip") {
    CoachLocalTipCard(
        tip: CoachLocalTip(
            kind: .newUser,
            title: "Log your first workout",
            message: "Start a workout from Home, log a few sets, and your tip will adapt to what you train. Templates like Push A are a quick way to begin.",
            systemImage: "figure.strengthtraining.traditional"
        )
    )
    .padding()
    .carbideScreen()
}

#Preview("Local tip dark") {
    CoachLocalTipCard(
        tip: CoachLocalTip(
            kind: .lowReadiness,
            title: "Take it a little easier today",
            message: "Your readiness is 32/100 today. A lighter session, technique work, or an easy Zone 2 day all keep you moving.",
            systemImage: "leaf"
        )
    )
    .padding()
    .carbideScreen()
    .preferredColorScheme(.dark)
}

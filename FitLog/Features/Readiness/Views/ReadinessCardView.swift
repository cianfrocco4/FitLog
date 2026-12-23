//
//  ReadinessCardView.swift
//  FitLog
//

import SwiftUI

struct ReadinessCardView: View {
    let score: ReadinessScore?
    let isLoading: Bool
    var healthConnectState: ReadinessHealthConnectState = .hidden
    /// Free-user soft CTA; tap opens Premium (no auto sheet). Kept for call-site compatibility.
    var showPremiumTrendsCTA: Bool = false
    var onTap: () -> Void
    var onConnectHealth: (() -> Void)?
    var onUnlockTrends: (() -> Void)?
    var isConnectInFlight: Bool = false

    private var presentation: HomeReadinessStripPresentation {
        HomeReadinessStripPresentation.make(
            score: score,
            isLoading: isLoading,
            healthConnectState: healthConnectState
        )
    }

    var body: some View {
        Button(action: primaryAction) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: HomeUtilityRowLayout.readinessSystemImage)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .frame(width: HomeUtilityRowLayout.leadingIconWidth)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(presentation.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(FitlogPalette.primaryText)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if let subtitle = presentation.subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(FitlogPalette.secondaryText)
                    }
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(presentation.connectsHealthOnTap && isConnectInFlight)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(FitlogPalette.hairline)
                .frame(height: 1)
        }
        .accessibilityLabel(presentation.accessibilityLabel)
        .accessibilityHint(presentation.accessibilityHint)
        .accessibilityIdentifier(presentation.connectsHealthOnTap ? "home.readiness.connectHealth" : "home.readiness.strip")
    }

    private func primaryAction() {
        if presentation.connectsHealthOnTap {
            if let onConnectHealth {
                onConnectHealth()
            } else {
                onTap()
            }
        } else {
            onTap()
        }
    }
}

#Preview("Connect") {
    ReadinessCardView(
        score: ReadinessScore(
            id: UUID(),
            dayKey: "2026-06-28",
            computedAt: Date(),
            score: 72,
            band: .good,
            summary: "Good readiness (72/100). You're recovered enough for a solid training day.",
            components: []
        ),
        isLoading: false,
        healthConnectState: .connect,
        onTap: {},
        onConnectHealth: {}
    )
    .padding()
    .preferredColorScheme(.dark)
}

#Preview("Measured") {
    ReadinessCardView(
        score: .uiTestMeasured(score: 85, dayKey: "2026-06-28"),
        isLoading: false,
        healthConnectState: .hidden,
        onTap: {},
        onConnectHealth: nil
    )
    .padding()
    .preferredColorScheme(.dark)
}

#Preview("No data") {
    ReadinessCardView(
        score: ReadinessScore(
            id: UUID(),
            dayKey: "2026-06-28",
            computedAt: Date(),
            score: 58,
            band: .moderate,
            summary: "Moderate readiness based on training load.",
            components: []
        ),
        isLoading: false,
        healthConnectState: .noData,
        onTap: {},
        onConnectHealth: {}
    )
    .padding()
}

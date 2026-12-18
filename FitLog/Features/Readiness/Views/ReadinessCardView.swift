//
//  ReadinessCardView.swift
//  FitLog
//

import SwiftUI

struct ReadinessCardView: View {
    let score: ReadinessScore?
    let isLoading: Bool
    var healthConnectState: ReadinessHealthConnectState = .hidden
    /// Free-user soft CTA; tap opens Premium (no auto sheet).
    var showPremiumTrendsCTA: Bool = false
    var onTap: () -> Void
    var onConnectHealth: (() -> Void)?
    var onUnlockTrends: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button(action: onTap) {
                HStack(spacing: 16) {
                    readinessGauge
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Readiness")
                            .font(.headline)
                            .foregroundStyle(FitlogPalette.primaryText)
                        if isLoading {
                            Text("Updating readiness…")
                                .font(.subheadline)
                                .foregroundStyle(FitlogPalette.secondaryText)
                        } else if let score, score.isMeasured {
                            Text(statusTitle(for: score.band))
                                .font(.caption.weight(.bold))
                                .tracking(0.8)
                                .foregroundStyle(statusColor(for: score.band))
                            Text(score.summary)
                                .font(.subheadline)
                                .foregroundStyle(FitlogPalette.secondaryText)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        } else if let score {
                            Text(score.summary)
                                .font(.subheadline)
                                .foregroundStyle(FitlogPalette.secondaryText)
                                .lineLimit(3)
                                .multilineTextAlignment(.leading)
                        } else {
                            Text("Training load only until Apple Health is connected.")
                                .font(.subheadline)
                                .foregroundStyle(FitlogPalette.secondaryText)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FitlogPalette.steel)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(readinessAccessibilityLabel)
            .accessibilityHint("Opens readiness details and how your score is calculated")

            if let score, !isLoading, score.isMeasured {
                metricTiles(for: score)
            }

            switch healthConnectState {
            case .hidden:
                EmptyView()
            case .connect:
                if let onConnectHealth {
                    Button(action: onConnectHealth) {
                        Label("Connect Apple Health", systemImage: "heart.text.square.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityHint("Requests permission to read sleep, heart rate, and HRV from Apple Health")
                }
            case .noData:
                Label {
                    Text("No Apple Health recovery data found yet. Sleep, HRV, or resting heart rate from Apple Watch or other sources will improve this score.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "heart.slash")
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel("No Apple Health recovery data found yet")
            }

            if showPremiumTrendsCTA, score != nil, let onUnlockTrends {
                Button(action: onUnlockTrends) {
                    Label("Trends unlock with Premium", systemImage: "chart.line.uptrend.xyaxis")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.borderless)
                .accessibilityHint("Shows Premium options for readiness trends")
            }
        }
        .padding()
        .carbideCardChrome()
    }

    private var measuredScore: ReadinessScore? {
        guard let score, score.isMeasured else { return nil }
        return score
    }

    private var readinessGauge: some View {
        let color = measuredScore.map { statusColor(for: $0.band) } ?? FitlogPalette.steel
        return ZStack {
            ChamferedHexagon()
                .stroke(color.opacity(0.35), lineWidth: 8)
            ChamferedHexagon()
                .stroke(color, lineWidth: 2.5)
                .shadow(color: color.opacity(0.55), radius: 8)
            VStack(spacing: 2) {
                Text(isLoading || measuredScore == nil ? "—" : "\(measuredScore?.score ?? 0)")
                    .font(.system(size: 28, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(color)
                if let measuredScore, !isLoading {
                    Text(statusTitle(for: measuredScore.band))
                        .font(.system(size: 8, weight: .bold))
                        .tracking(0.4)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(color)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 10)
                }
            }
        }
        .frame(width: 112, height: 104)
        .accessibilityHidden(true)
    }

    private func metricTiles(for score: ReadinessScore) -> some View {
        let kinds: [ReadinessComponentKind] = [.hrv, .sleep, .restingHeartRate]
        return HStack(spacing: 8) {
            ForEach(kinds, id: \.self) { kind in
                let component = score.components.first { $0.kind == kind }
                VStack(spacing: 4) {
                    Text(tileTitle(kind))
                        .font(.caption2.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(FitlogPalette.secondaryText)
                    Text(component?.tileMeasurement ?? "—")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(FitlogPalette.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .padding(.horizontal, 4)
                .background(FitlogPalette.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(FitlogPalette.cardBorder, lineWidth: 1)
                )
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(tileTitle(kind)) \(component?.tileMeasurement ?? "unavailable")")
            }
        }
    }

    private func tileTitle(_ kind: ReadinessComponentKind) -> String {
        switch kind {
        case .hrv: return "HRV"
        case .sleep: return "SLEEP"
        case .restingHeartRate: return "RHR"
        case .trainingLoad: return "LOAD"
        }
    }

    private func statusTitle(for band: ReadinessBand) -> String {
        switch band {
        case .optimal: return "READY TO PUSH"
        case .good: return "READY"
        case .moderate: return "MODERATE"
        case .low: return "RECOVER"
        }
    }

    private func statusColor(for band: ReadinessBand) -> Color {
        switch band {
        case .optimal, .good: return FitlogPalette.success
        case .moderate: return FitlogPalette.caution
        case .low: return FitlogPalette.destructive
        }
    }

    private var readinessAccessibilityLabel: String {
        if isLoading {
            return "Updating readiness"
        }
        if let score, score.isMeasured {
            return "Readiness score \(score.score) out of 100. \(score.band.displayTitle)."
        }
        if let score {
            return "Readiness score unavailable. \(score.summary)"
        }
        return "Readiness score unavailable"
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
        onConnectHealth: nil
    )
    .padding()
}

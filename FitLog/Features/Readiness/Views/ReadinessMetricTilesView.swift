//
//  ReadinessMetricTilesView.swift
//  FitLog
//
//  HRV / Sleep / RHR tiles for the Readiness detail sheet.
//

import SwiftUI

struct ReadinessMetricTilesView: View {
    let score: ReadinessScore

    var body: some View {
        let kinds: [ReadinessComponentKind] = [.hrv, .sleep, .restingHeartRate]
        HStack(spacing: 8) {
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
}

#Preview("Measured tiles") {
    ReadinessMetricTilesView(score: .uiTestMeasured(score: 88, dayKey: "2026-06-28"))
        .padding()
        .preferredColorScheme(.dark)
}

//
//  HistoryChartScrubReadoutView.swift
//  FitLog
//
//  Reserved-height hero readout so live scrubbing never shifts the chart.
//

import SwiftUI

struct HistoryChartScrubReadoutView: View {
    let readout: HistoryChartScrubReadout
    var accessibilityIdentifier: String = FitLogA11yID.historyHeroReadout
    /// Exercise charts keep a third line reserved so L/R copy does not shift the plot.
    var reservesDetailLine: Bool = false

    /// Long enough to wrap to two caption lines, matching the longest L/R volume copy.
    private static let detailSizer = "L 0000.0 kg·rep · R 0000.0 kg·rep"

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(readout.valueText)
                .font(.title2.weight(.semibold).monospacedDigit())
                .foregroundStyle(FitlogPalette.primaryText)
                .lineLimit(2, reservesSpace: true)
                .minimumScaleFactor(0.7)
            Text(readout.captionText)
                .carbideCaption()
                .foregroundStyle(FitlogPalette.secondaryText)
                .lineLimit(2, reservesSpace: true)
                .minimumScaleFactor(0.8)
            if reservesDetailLine || readout.detailText != nil {
                ZStack(alignment: .topLeading) {
                    Text(Self.detailSizer)
                        .font(.caption.weight(.medium).monospacedDigit())
                        .lineLimit(2, reservesSpace: true)
                        .minimumScaleFactor(0.8)
                        .hidden()
                    Text(readout.detailText ?? " ")
                        .font(.caption.weight(.medium).monospacedDigit())
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .lineLimit(2, reservesSpace: true)
                        .minimumScaleFactor(0.8)
                        .opacity(readout.detailText == nil ? 0 : 1)
                        .accessibilityHidden(readout.detailText == nil)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(readout.accessibilityAnnouncement)
        .accessibilityIdentifier(accessibilityIdentifier)
    }
}

#Preview("Summary dark") {
    HistoryChartScrubReadoutView(
        readout: HistoryChartScrubFormatting.summaryReadout(
            valueText: "12.4k lb·rep",
            captionText: "Last 30 days"
        )
    )
    .padding()
    .background(FitlogPalette.canvas)
    .preferredColorScheme(.dark)
}

#Preview("Scrubbing light") {
    HistoryChartScrubReadoutView(
        readout: HistoryChartScrubFormatting.selectedReadout(
            point: HistoryChartScrubPoint(
                id: "w1",
                date: Date(),
                value: 8400
            ),
            valueText: "8.4k lb·rep",
            datePrefix: "Week of"
        )
    )
    .padding()
    .background(FitlogPalette.canvas)
    .preferredColorScheme(.light)
}

#Preview("Dynamic Type") {
    HistoryChartScrubReadoutView(
        readout: HistoryChartScrubFormatting.selectedReadout(
            point: HistoryChartScrubPoint(
                id: "s1",
                date: Date(),
                value: 185,
                leftValue: 80,
                rightValue: 75
            ),
            valueText: "185 lb",
            unilateralText: "L 80 lb · R 75 lb"
        ),
        reservesDetailLine: true
    )
    .padding()
    .background(FitlogPalette.canvas)
    .environment(\.dynamicTypeSize, .accessibility2)
    .preferredColorScheme(.dark)
}

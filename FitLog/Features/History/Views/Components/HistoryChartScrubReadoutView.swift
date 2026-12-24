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

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(readout.valueText)
                .font(.title2.weight(.semibold).monospacedDigit())
                .foregroundStyle(FitlogPalette.primaryText)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
            Text(readout.captionText)
                .font(.caption)
                .foregroundStyle(FitlogPalette.secondaryText)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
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
        )
    )
    .padding()
    .background(FitlogPalette.canvas)
    .environment(\.dynamicTypeSize, .accessibility2)
    .preferredColorScheme(.dark)
}

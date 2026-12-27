//
//  HistoryStatsStrip.swift
//  FitLog
//
//  Compact History overview metrics without nested cards.
//

import SwiftUI

struct HistoryStatsStripItem: Identifiable {
    let id: String
    let title: String
    let value: String
    var deltaLine: (String, Color)? = nil
    var showsInfoButton: Bool = false
    var onInfo: (() -> Void)? = nil
}

struct HistoryStatsStrip: View {
    let items: [HistoryStatsStripItem]
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let columns = dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]

        LazyVGrid(columns: columns, alignment: .leading, spacing: CarbideSpacing.md) {
            ForEach(items) { item in
                VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
                    HStack(spacing: CarbideSpacing.xxs) {
                        Text(item.title)
                            .carbideCaption()
                            .foregroundStyle(FitlogPalette.secondaryText)
                        if item.showsInfoButton, let onInfo = item.onInfo {
                            Button(action: onInfo) {
                                Image(systemName: "info.circle")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                    .carbideTapTarget()
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Volume calculation info")
                        }
                    }
                    Text(item.value)
                        .font(.title3.weight(.semibold).monospacedDigit())
                        .foregroundStyle(FitlogPalette.primaryText)
                        .minimumScaleFactor(0.7)
                        .lineLimit(2)
                    if let deltaLine = item.deltaLine {
                        Text(deltaLine.0)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(deltaLine.1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, CarbideSpacing.xxs)
    }
}

#Preview("Stats strip") {
    HistoryStatsStrip(items: [
        HistoryStatsStripItem(id: "sessions", title: "Sessions", value: "8"),
        HistoryStatsStripItem(id: "volume", title: "Volume", value: "42.1k lb·rep", showsInfoButton: true, onInfo: {}),
        HistoryStatsStripItem(id: "avg", title: "Avg session", value: "52m"),
        HistoryStatsStripItem(id: "sets", title: "Total sets", value: "96"),
        HistoryStatsStripItem(id: "days", title: "Days trained", value: "6"),
        HistoryStatsStripItem(id: "streak", title: "Streak", value: "3 days")
    ])
    .padding()
    .carbideScreen()
}

#Preview("Stats strip Dark") {
    HistoryStatsStrip(items: [
        HistoryStatsStripItem(id: "sessions", title: "Sessions", value: "8"),
        HistoryStatsStripItem(id: "volume", title: "Volume", value: "42.1k")
    ])
    .padding()
    .carbideScreen()
    .preferredColorScheme(.dark)
}

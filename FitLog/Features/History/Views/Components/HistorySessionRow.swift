//
//  HistorySessionRow.swift
//  FitLog
//

import SwiftUI

struct HistorySessionRow: View {
    let session: WorkoutSession
    let summary: HistorySessionSummary
    let volumeUnit: WeightDisplayUnit
    var showsYesterdayBadge = false

    private var dateText: String {
        HistoryFormatters.formatDateTime(session.endTime ?? session.startTime)
    }

    private var durationText: String {
        HistoryFormatters.formatAvgDuration(summary.durationSeconds)
    }

    private var volumeText: String {
        WeightStoreConversion.formatVolumeLbRep(summary.volume, unit: volumeUnit)
    }

    private var primaryMetric: String {
        HistorySessionRowPresentation.trailingPrimaryMetric(
            volume: summary.volume,
            volumeText: volumeText,
            durationSeconds: summary.durationSeconds,
            durationText: durationText
        )
    }

    private var secondaryMetric: String {
        HistorySessionRowPresentation.trailingSecondaryMetric(
            volume: summary.volume,
            durationText: durationText,
            prCount: summary.prKinds.count
        )
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(session.workout.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(FitlogPalette.primaryText)
                        .lineLimit(2)
                    if showsYesterdayBadge {
                        Text(HistoryRepeatYesterdaySummary.caption)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(FitlogPalette.accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(FitlogPalette.accent.opacity(0.15), in: Capsule())
                            .accessibilityLabel(HistoryRepeatYesterdaySummary.caption)
                    }
                }
                Text(dateText)
                    .font(.caption)
                    .foregroundStyle(FitlogPalette.secondaryText)
                Text("\(summary.setCount) sets")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 3) {
                Text(primaryMetric)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FitlogPalette.primaryText)
                    .multilineTextAlignment(.trailing)
                if !secondaryMetric.isEmpty {
                    Text(secondaryMetric)
                        .font(.caption)
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .multilineTextAlignment(.trailing)
                }
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            HistorySessionRowPresentation.accessibilitySummary(
                workoutName: session.workout.name,
                dateText: dateText,
                setCount: summary.setCount,
                primaryMetric: primaryMetric,
                secondaryMetric: secondaryMetric,
                yesterdayCaption: showsYesterdayBadge ? HistoryRepeatYesterdaySummary.caption : nil
            )
        )
    }
}

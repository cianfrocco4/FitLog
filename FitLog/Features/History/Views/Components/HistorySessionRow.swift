//
//  HistorySessionRow.swift
//  FitLog
//

import SwiftUI

struct HistorySessionRow: View {
    let session: WorkoutSession
    let summary: HistorySessionSummary
    let volumeUnit: WeightDisplayUnit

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
        HStack(alignment: .center, spacing: CarbideSpacing.sm) {
            VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
                Text(session.workout.name)
                    .carbideRowTitle()
                    .foregroundStyle(FitlogPalette.primaryText)
                    .lineLimit(2)
                Text(dateText)
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.secondaryText)
                Text("\(summary.setCount) sets")
                    .carbideCaption()
                    .foregroundStyle(.tertiary)
            }

            Spacer(minLength: CarbideSpacing.xs)

            VStack(alignment: .trailing, spacing: 3) {
                Text(primaryMetric)
                    .carbideTabularNumericPill()
                    .foregroundStyle(FitlogPalette.primaryText)
                    .multilineTextAlignment(.trailing)
                if !secondaryMetric.isEmpty {
                    Text(secondaryMetric)
                        .carbideCaption()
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
                secondaryMetric: secondaryMetric
            )
        )
    }
}

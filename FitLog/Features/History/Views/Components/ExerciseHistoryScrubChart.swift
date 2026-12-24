//
//  ExerciseHistoryScrubChart.swift
//  FitLog
//
//  Scrubbable est. 1RM, top-set, and volume charts for exercise History.
//

import Charts
import SwiftUI

struct ExerciseHistoryScrubChart: View {
    let title: String
    let kind: HistoryExerciseChartKind
    let points: [HistoryChartScrubPoint]
    let unit: WeightDisplayUnit
    let accessibilitySummary: String

    @State private var selectedIndex: Int?
    @State private var hapticTick = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var dates: [Date] { points.map(\.date) }

    private var plotPoints: [(date: Date, y: Double)] {
        points.map { point in
            (point.date, displayValue(point.value))
        }
    }

    private var readout: HistoryChartScrubReadout {
        let peak = HistoryExerciseChartPresentation.peakValue(in: points)
        return HistoryChartScrubFormatting.readout(
            points: points,
            selectedIndex: selectedIndex,
            summaryValueText: peak.map { formattedValue($0) } ?? "—",
            summaryCaption: summaryCaption,
            valueText: { formattedValue($0.value) },
            unilateralText: { point in
                switch kind {
                case .estimatedOneRM, .topSet:
                    return HistoryChartScrubFormatting.unilateralLoadText(
                        left: point.leftValue,
                        right: point.rightValue,
                        unit: unit
                    )
                case .volume:
                    return HistoryChartScrubFormatting.unilateralVolumeText(
                        left: point.leftValue,
                        right: point.rightValue,
                        unit: unit
                    )
                }
            }
        )
    }

    private var summaryCaption: String {
        switch kind {
        case .estimatedOneRM: return "Peak estimated 1RM"
        case .topSet: return "Peak top set"
        case .volume: return "Peak session volume"
        }
    }

    var body: some View {
        HistoryChartCard(title: title) {
            VStack(alignment: .leading, spacing: 10) {
                HistoryChartScrubReadoutView(
                    readout: readout,
                    accessibilityIdentifier: "\(FitLogA11yID.historyExerciseChart).\(kind.rawValue).readout",
                    reservesDetailLine: true
                )
                Chart {
                    ForEach(Array(plotPoints.enumerated()), id: \.offset) { index, sample in
                        switch kind {
                        case .volume:
                            BarMark(
                                x: .value("Session", sample.date),
                                y: .value(axisLabel, sample.y)
                            )
                            .foregroundStyle(
                                FitlogPalette.accent.opacity(
                                    selectedIndex == nil || selectedIndex == index ? 1 : 0.38
                                )
                            )
                        case .estimatedOneRM, .topSet:
                            AreaMark(
                                x: .value("Session", sample.date),
                                y: .value(axisLabel, sample.y)
                            )
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [
                                        FitlogPalette.chartSecondary.opacity(0.28),
                                        FitlogPalette.chartSecondary.opacity(0.06)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .interpolationMethod(.catmullRom)
                            LineMark(
                                x: .value("Session", sample.date),
                                y: .value(axisLabel, sample.y)
                            )
                            .foregroundStyle(FitlogPalette.chartSecondary)
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineJoin: .round))
                            .interpolationMethod(.catmullRom)
                            PointMark(
                                x: .value("Session", sample.date),
                                y: .value(axisLabel, sample.y)
                            )
                            .foregroundStyle(FitlogPalette.chartSecondary)
                            .symbolSize(selectedIndex == index ? 78 : 36)
                        }
                    }
                    if let selectedIndex, points.indices.contains(selectedIndex) {
                        RuleMark(x: .value("Selected", points[selectedIndex].date))
                            .foregroundStyle(FitlogPalette.cardBorder)
                            .lineStyle(StrokeStyle(lineWidth: 1))
                        PointMark(
                            x: .value("Session", points[selectedIndex].date),
                            y: .value(axisLabel, displayValue(points[selectedIndex].value))
                        )
                        .foregroundStyle(FitlogPalette.primaryText)
                        .symbolSize(64)
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day, count: max(1, points.count / 3))) { _ in
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                    }
                }
                .chartYAxis {
                    AxisMarks { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let n = value.as(Double.self) {
                                Text(HistoryFormatters.formatCompact(n))
                            }
                        }
                    }
                }
                .frame(height: kind == .volume ? 188 : 200)
                .historyChartScrubInteraction(
                    dates: dates,
                    accessibilitySummary: accessibilitySummary,
                    readout: readout,
                    selectedIndex: $selectedIndex,
                    hapticTick: $hapticTick,
                    accessibilityIdentifier: "\(FitLogA11yID.historyExerciseChart).\(kind.rawValue)"
                )
            }
        }
        .transaction { transaction in
            if reduceMotion {
                transaction.animation = nil
            }
        }
        .onChange(of: dates) { _, _ in
            selectedIndex = nil
        }
    }

    private var axisLabel: String {
        switch kind {
        case .estimatedOneRM, .topSet:
            return unit.shortLabel
        case .volume:
            return HistoryFormatters.volumeUnitLabel(weightUnit: unit)
        }
    }

    private func displayValue(_ stored: Double) -> Double {
        switch kind {
        case .estimatedOneRM, .topSet:
            return WeightStoreConversion.displayValue(storedPounds: stored, unit: unit)
        case .volume:
            return WeightStoreConversion.volumeDisplayValue(lbRep: stored, unit: unit)
        }
    }

    private func formattedValue(_ stored: Double) -> String {
        switch kind {
        case .estimatedOneRM, .topSet:
            return HistoryChartScrubFormatting.compactLoadText(stored, unit: unit)
        case .volume:
            return HistoryChartScrubFormatting.volumeText(stored, unit: unit)
        }
    }
}

#Preview("Est 1RM dark") {
    ExerciseHistoryScrubChart(
        title: "Strength trend (est. 1RM)",
        kind: .estimatedOneRM,
        points: [
            HistoryChartScrubPoint(id: "1", date: Date().addingTimeInterval(-86400 * 14), value: 185, leftValue: 80, rightValue: 75),
            HistoryChartScrubPoint(id: "2", date: Date().addingTimeInterval(-86400 * 7), value: 195, leftValue: 85, rightValue: 80),
            HistoryChartScrubPoint(id: "3", date: Date(), value: 205, leftValue: 90, rightValue: 82)
        ],
        unit: .pounds,
        accessibilitySummary: "Strength progression chart"
    )
    .padding()
    .background(FitlogPalette.canvas)
    .preferredColorScheme(.dark)
}

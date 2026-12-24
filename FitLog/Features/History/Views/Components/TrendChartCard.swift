//
//  TrendChartCard.swift
//  FitLog
//

import SwiftUI
import Charts

enum HistoryTrendChartStyle {
    case bar(color: Color)
    case areaLine(areaGradient: [Color], lineColor: Color)
}

struct TrendChartCard: View {
    let title: String
    let style: HistoryTrendChartStyle
    let weekStarts: [Date]
    let values: [Double]
    let priorWeekStarts: [Date]
    let priorValues: [Double]
    let showComparison: Bool
    let average: Double?
    let averageLabel: String
    let yAxisFormatter: (Double) -> String
    let selectionAnnotation: (Date, Double) -> String
    let accessibilitySummary: String
    @Binding var selectedWeek: Date?
    var summaryValueText: String = ""
    var summaryCaption: String = ""
    var datePrefix: String? = "Week of"
    var valueText: ((Double) -> String)? = nil
    var chartAccessibilityIdentifier: String = FitLogA11yID.historyHeroChart
    var showsReadout: Bool = true

    @State private var selectedIndex: Int?
    @State private var hapticTick = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var points: [HistoryChartScrubPoint] {
        zip(weekStarts, values).enumerated().map { index, pair in
            HistoryChartScrubPoint(
                id: "\(index)-\(pair.0.timeIntervalSince1970)",
                date: pair.0,
                value: pair.1
            )
        }
    }

    private var readout: HistoryChartScrubReadout {
        HistoryChartScrubFormatting.readout(
            points: points,
            selectedIndex: selectedIndex,
            summaryValueText: summaryValueText.isEmpty ? fallbackSummaryValue : summaryValueText,
            summaryCaption: summaryCaption.isEmpty ? title : summaryCaption,
            valueText: { point in
                if let valueText {
                    return valueText(point.value)
                }
                return yAxisFormatter(point.value)
            },
            datePrefix: datePrefix
        )
    }

    private var fallbackSummaryValue: String {
        guard let last = values.last else { return "—" }
        return yAxisFormatter(last)
    }

    var body: some View {
        HistoryChartCard(title: title) {
            VStack(alignment: .leading, spacing: 10) {
                if showsReadout {
                    HistoryChartScrubReadoutView(readout: readout)
                }
                Chart {
                    chartMarks
                    averageRule
                    selectionMarks
                    priorMarks
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .weekOfYear)) { _ in
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                    }
                }
                .chartYAxis {
                    AxisMarks { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let n = value.as(Double.self) {
                                Text(yAxisFormatter(n))
                            }
                        }
                    }
                }
                .frame(height: 196)
                .historyChartScrubInteraction(
                    dates: weekStarts,
                    accessibilitySummary: accessibilitySummary,
                    readout: readout,
                    selectedIndex: $selectedIndex,
                    hapticTick: $hapticTick,
                    accessibilityIdentifier: chartAccessibilityIdentifier
                )
                .accessibilityChartDescriptor(
                    TrendChartAXDescriptor(
                        title: title,
                        weekStarts: weekStarts,
                        values: values,
                        valueAxisTitle: "Value",
                        valueFormatter: yAxisFormatter
                    )
                )
            }
        }
        .onChange(of: selectedIndex) { _, index in
            let nextWeek: Date? = {
                guard let index, weekStarts.indices.contains(index) else { return nil }
                return weekStarts[index]
            }()
            if selectedWeek != nextWeek {
                selectedWeek = nextWeek
            }
        }
        .onChange(of: selectedWeek) { _, week in
            if week == nil {
                if selectedIndex != nil {
                    selectedIndex = nil
                }
            } else if let week,
                      let index = HistoryChartScrubSelection.nearestIndex(for: week, in: weekStarts),
                      selectedIndex != index {
                selectedIndex = index
            }
        }
        .onChange(of: weekStarts) { _, _ in
            selectedIndex = nil
            selectedWeek = nil
        }
        .transaction { transaction in
            if reduceMotion {
                transaction.animation = nil
            }
        }
    }

    @ChartContentBuilder
    private var chartMarks: some ChartContent {
        ForEach(Array(zip(weekStarts, values).enumerated()), id: \.offset) { index, pair in
            let weekStart = pair.0
            let value = pair.1
            let isSelected = selectedIndex == index
            switch style {
            case .bar(let color):
                BarMark(
                    x: .value("Week", weekStart),
                    y: .value("Value", value)
                )
                .foregroundStyle(isSelected ? color : color.opacity(selectedIndex == nil ? 1 : 0.38))
                .accessibilityLabel("Week of \(HistoryFormatters.formatMediumDate(weekStart))")
                .accessibilityValue(yAxisFormatter(value))
            case .areaLine(let gradientColors, let lineColor):
                AreaMark(
                    x: .value("Week", weekStart),
                    y: .value("Value", value)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: gradientColors,
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .interpolationMethod(.catmullRom)
                LineMark(
                    x: .value("Week", weekStart),
                    y: .value("Value", value)
                )
                .foregroundStyle(lineColor)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineJoin: .round))
                .interpolationMethod(.catmullRom)
                .accessibilityLabel("Week of \(HistoryFormatters.formatMediumDate(weekStart))")
                .accessibilityValue(yAxisFormatter(value))
                PointMark(
                    x: .value("Week", weekStart),
                    y: .value("Value", value)
                )
                .foregroundStyle(lineColor)
                .symbolSize(isSelected ? 78 : 28)
                .opacity(selectedIndex == nil || isSelected ? 1 : 0.35)
            }
        }
    }

    @ChartContentBuilder
    private var priorMarks: some ChartContent {
        if showComparison {
            ForEach(Array(zip(priorWeekStarts, priorValues)), id: \.0) { weekStart, value in
                LineMark(
                    x: .value("Week", weekStart),
                    y: .value("Prior", value)
                )
                .foregroundStyle(Color.secondary.opacity(0.55))
                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                .interpolationMethod(.catmullRom)
            }
        }
    }

    @ChartContentBuilder
    private var averageRule: some ChartContent {
        if let average {
            RuleMark(y: .value("Avg", average))
                .foregroundStyle(Color.secondary.opacity(0.45))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 4]))
                .annotation(position: .top, alignment: .trailing) {
                    Text(averageLabel)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
        }
    }

    @ChartContentBuilder
    private var selectionMarks: some ChartContent {
        if let selectedIndex,
           weekStarts.indices.contains(selectedIndex),
           values.indices.contains(selectedIndex) {
            let week = weekStarts[selectedIndex]
            RuleMark(x: .value("Selected", week))
                .foregroundStyle(FitlogPalette.cardBorder)
                .lineStyle(StrokeStyle(lineWidth: 1))
            PointMark(
                x: .value("Week", week),
                y: .value("Value", values[selectedIndex])
            )
            .foregroundStyle(FitlogPalette.primaryText)
            .symbolSize(64)
            .accessibilityHidden(true)
        }
    }
}

struct CardioTrendChartCard: View {
    let weeklyCardio: [WeekCardioData]
    let priorWeeklyCardio: [WeekCardioData]
    let showComparison: Bool
    let average: Double?
    @Binding var selectedWeek: Date?

    @State private var selectedIndex: Int?
    @State private var hapticTick = 0

    private var dates: [Date] { weeklyCardio.map(\.weekStart) }

    private var points: [HistoryChartScrubPoint] {
        weeklyCardio.map { row in
            HistoryChartScrubPoint(
                id: row.weekStart.timeIntervalSince1970.description,
                date: row.weekStart,
                value: row.minutes
            )
        }
    }

    private var readout: HistoryChartScrubReadout {
        let total = weeklyCardio.reduce(0.0) { $0 + $1.minutes }
        return HistoryChartScrubFormatting.readout(
            points: points,
            selectedIndex: selectedIndex,
            summaryValueText: "\(Int(total.rounded())) min",
            summaryCaption: "Cardio in this range",
            valueText: { point in
                "\(Int(point.value.rounded())) min"
            },
            datePrefix: "Week of"
        )
    }

    var body: some View {
        HistoryChartCard(title: "Cardio volume") {
            if weeklyCardio.isEmpty {
                CardioEmptyStateView(
                    title: "No cardio in this range",
                    message: "Complete a cardio or hybrid workout to see weekly minutes and distance here.",
                    primaryTitle: "Build cardio workout",
                    onPrimary: {
                        NotificationCenter.default.post(
                            name: .fitlogPresentNewWorkout,
                            object: NewWorkoutLaunchHint.cardioFirst
                        )
                    },
                    secondaryTitle: nil,
                    onSecondary: nil
                )
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    HistoryChartScrubReadoutView(readout: readout)
                    Chart {
                        ForEach(weeklyCardio) { row in
                            BarMark(
                                x: .value("Week", row.weekStart),
                                y: .value("Minutes", row.minutes)
                            )
                            .foregroundStyle(
                                FitlogPalette.chartSecondary.opacity(
                                    selectedIndex == nil || dates.firstIndex(of: row.weekStart) == selectedIndex
                                        ? 1
                                        : 0.38
                                )
                            )
                            .annotation(position: .top, spacing: 2) {
                                if row.distanceKm >= 0.1 {
                                    Text(String(format: "%.1f km", row.distanceKm))
                                        .font(.caption2)
                                        .foregroundStyle(FitlogPalette.success)
                                }
                            }
                        }
                        if showComparison {
                            ForEach(priorWeeklyCardio) { row in
                                LineMark(
                                    x: .value("Week", row.weekStart),
                                    y: .value("Prior minutes", row.minutes)
                                )
                                .foregroundStyle(Color.secondary.opacity(0.55))
                                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                            }
                        }
                        if let average {
                            RuleMark(y: .value("Avg minutes", average))
                                .foregroundStyle(Color.secondary.opacity(0.45))
                                .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 4]))
                                .annotation(position: .top, alignment: .trailing) {
                                    Text("avg \(Int(average.rounded()))m")
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                        }
                        if let selectedIndex, dates.indices.contains(selectedIndex) {
                            RuleMark(x: .value("Selected", dates[selectedIndex]))
                                .foregroundStyle(FitlogPalette.cardBorder)
                                .lineStyle(StrokeStyle(lineWidth: 1))
                        }
                    }
                    .chartXAxis {
                        AxisMarks(values: .stride(by: .weekOfYear)) { _ in
                            AxisGridLine()
                            AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                        }
                    }
                    .chartYAxis {
                        AxisMarks { value in
                            AxisGridLine()
                            AxisValueLabel {
                                if let m = value.as(Double.self) {
                                    Text("\(Int(m))m")
                                }
                            }
                        }
                    }
                    .frame(height: 196)
                    .historyChartScrubInteraction(
                        dates: dates,
                        accessibilitySummary: "Weekly cardio minutes with distance labels",
                        readout: readout,
                        selectedIndex: $selectedIndex,
                        hapticTick: $hapticTick,
                        accessibilityIdentifier: "fitlog.history.cardio.chart"
                    )
                    .accessibilityChartDescriptor(CardioTrendChartAXDescriptor(weeklyCardio: weeklyCardio))
                }
                .onChange(of: selectedIndex) { _, index in
                    if let index, dates.indices.contains(index) {
                        selectedWeek = dates[index]
                    } else {
                        selectedWeek = nil
                    }
                }
                .onChange(of: selectedWeek) { _, week in
                    if week == nil {
                        selectedIndex = nil
                    }
                }
                .onChange(of: dates) { _, _ in
                    selectedIndex = nil
                    selectedWeek = nil
                }
            }
        }
    }
}

#Preview("Volume hero dark") {
    let weeks = (0..<6).compactMap { Calendar.current.date(byAdding: .weekOfYear, value: -$0, to: Date()) }.reversed()
    TrendChartCard(
        title: "Volume per week (lb·rep)",
        style: .areaLine(
            areaGradient: [FitlogPalette.caution.opacity(0.35), FitlogPalette.caution.opacity(0.06)],
            lineColor: FitlogPalette.caution
        ),
        weekStarts: Array(weeks),
        values: [4200, 5100, 4800, 6200, 5900, 7100],
        priorWeekStarts: [],
        priorValues: [],
        showComparison: false,
        average: 5500,
        averageLabel: "avg 5.5k",
        yAxisFormatter: HistoryFormatters.formatCompact,
        selectionAnnotation: { week, value in
            "Week of \(HistoryFormatters.formatMediumDate(week)): \(HistoryFormatters.formatCompact(value))"
        },
        accessibilitySummary: "Weekly training volume trend chart",
        selectedWeek: .constant(nil),
        summaryValueText: "33.3k lb·rep",
        summaryCaption: "Last 30 days",
        valueText: { "\(HistoryFormatters.formatCompact($0)) lb·rep" }
    )
    .padding()
    .background(FitlogPalette.canvas)
    .preferredColorScheme(.dark)
}

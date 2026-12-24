//
//  HistoryChartScrubReadout.swift
//  FitLog
//
//  Formats History chart hero / scrub copy, including unilateral L/R values.
//  Layout stays reserved so live scrubbing never jumps the chart.
//

import Foundation

struct HistoryChartScrubReadout: Equatable, Sendable {
    var valueText: String
    var captionText: String
    var detailText: String?
    var accessibilityAnnouncement: String
    var isScrubbing: Bool
}

enum HistoryChartScrubFormatting {
    static func loadText(_ storedPounds: Double, unit: WeightDisplayUnit) -> String {
        let display = WeightStoreConversion.displayValue(storedPounds: storedPounds, unit: unit)
        return "\(WeightStoreConversion.formatDisplay(display)) \(unit.shortLabel)"
    }

    static func compactLoadText(_ storedPounds: Double, unit: WeightDisplayUnit) -> String {
        let display = WeightStoreConversion.displayValue(storedPounds: storedPounds, unit: unit)
        return "\(HistoryFormatters.formatCompact(display)) \(unit.shortLabel)"
    }

    static func volumeText(_ lbRep: Double, unit: WeightDisplayUnit) -> String {
        let display = WeightStoreConversion.volumeDisplayValue(lbRep: lbRep, unit: unit)
        return "\(HistoryFormatters.formatCompact(display)) \(HistoryFormatters.volumeUnitLabel(weightUnit: unit))"
    }

    static func countText(_ value: Double, noun: String) -> String {
        let rounded = Int(value.rounded())
        let suffix = rounded == 1 ? noun : "\(noun)s"
        return "\(rounded) \(suffix)"
    }

    /// Compact `L 80 lb · R 75 lb` when either side is present.
    static func unilateralLoadText(
        left: Double?,
        right: Double?,
        unit: WeightDisplayUnit
    ) -> String? {
        guard left != nil || right != nil else { return nil }
        let leftText = left.map { compactLoadText($0, unit: unit) } ?? "—"
        let rightText = right.map { compactLoadText($0, unit: unit) } ?? "—"
        return "L \(leftText) · R \(rightText)"
    }

    static func unilateralVolumeText(
        left: Double?,
        right: Double?,
        unit: WeightDisplayUnit
    ) -> String? {
        guard left != nil || right != nil else { return nil }
        let leftText = left.map { volumeText($0, unit: unit) } ?? "—"
        let rightText = right.map { volumeText($0, unit: unit) } ?? "—"
        return "L \(leftText) · R \(rightText)"
    }

    static func dateCaption(_ date: Date, prefix: String? = nil) -> String {
        let formatted = HistoryFormatters.formatMediumDate(date)
        if let prefix, !prefix.isEmpty {
            return "\(prefix) \(formatted)"
        }
        return formatted
    }

    static func announcement(
        dateCaption: String,
        valueText: String,
        unilateralText: String?
    ) -> String {
        if let unilateralText, !unilateralText.isEmpty {
            return "\(dateCaption), \(valueText), \(unilateralText)"
        }
        return "\(dateCaption), \(valueText)"
    }

    static func summaryReadout(
        valueText: String,
        captionText: String
    ) -> HistoryChartScrubReadout {
        HistoryChartScrubReadout(
            valueText: valueText,
            captionText: captionText,
            detailText: nil,
            accessibilityAnnouncement: "\(captionText), \(valueText)",
            isScrubbing: false
        )
    }

    static func selectedReadout(
        point: HistoryChartScrubPoint,
        valueText: String,
        datePrefix: String? = nil,
        unilateralText: String? = nil
    ) -> HistoryChartScrubReadout {
        let caption = dateCaption(point.date, prefix: datePrefix)
        return HistoryChartScrubReadout(
            valueText: valueText,
            captionText: caption,
            detailText: unilateralText,
            accessibilityAnnouncement: announcement(
                dateCaption: caption,
                valueText: valueText,
                unilateralText: unilateralText
            ),
            isScrubbing: true
        )
    }

    static func readout(
        points: [HistoryChartScrubPoint],
        selectedIndex: Int?,
        summaryValueText: String,
        summaryCaption: String,
        valueText: (HistoryChartScrubPoint) -> String,
        datePrefix: String? = nil,
        unilateralText: (HistoryChartScrubPoint) -> String? = { _ in nil }
    ) -> HistoryChartScrubReadout {
        guard let selectedIndex,
              let clamped = HistoryChartScrubSelection.clampedIndex(selectedIndex, count: points.count)
        else {
            return summaryReadout(valueText: summaryValueText, captionText: summaryCaption)
        }
        let point = points[clamped]
        return selectedReadout(
            point: point,
            valueText: valueText(point),
            datePrefix: datePrefix,
            unilateralText: unilateralText(point)
        )
    }
}

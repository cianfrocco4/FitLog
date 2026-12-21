//
//  HistorySessionRowPresentation.swift
//  FitLog
//
//  Right-aligned History session metrics for compact hairline rows.
//

import Foundation

enum HistorySessionRowPresentation {
    static func trailingPrimaryMetric(
        volume: Double,
        volumeText: String,
        durationSeconds: Int,
        durationText: String
    ) -> String {
        if volume > 0 {
            return volumeText
        }
        return durationText.isEmpty ? HistoryFormatters.formatAvgDuration(durationSeconds) : durationText
    }

    static func trailingSecondaryMetric(
        volume: Double,
        durationText: String,
        prCount: Int
    ) -> String {
        let durationAlreadyPrimary = volume <= 0
        let showsDuration = !durationAlreadyPrimary && !durationText.isEmpty && durationText != "—"
        let prLabel: String? = {
            guard prCount > 0 else { return nil }
            return prCount == 1 ? "1 PR" : "\(prCount) PRs"
        }()

        switch (showsDuration, prLabel) {
        case (true, let pr?):
            return "\(durationText) · \(pr)"
        case (true, nil):
            return durationText
        case (false, let pr?):
            return pr
        case (false, nil):
            return ""
        }
    }

    static func accessibilitySummary(
        workoutName: String,
        dateText: String,
        setCount: Int,
        primaryMetric: String,
        secondaryMetric: String,
        yesterdayCaption: String? = nil
    ) -> String {
        var parts = [workoutName]
        if let yesterdayCaption, !yesterdayCaption.isEmpty {
            parts.append(yesterdayCaption)
        }
        parts.append(dateText)
        parts.append("\(setCount) sets")
        if !primaryMetric.isEmpty, primaryMetric != "—" {
            parts.append(primaryMetric)
        }
        if !secondaryMetric.isEmpty, secondaryMetric != "—" {
            parts.append(secondaryMetric)
        }
        return parts.joined(separator: ", ")
    }
}

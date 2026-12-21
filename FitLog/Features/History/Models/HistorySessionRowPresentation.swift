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
        durationText: String,
        prCount: Int
    ) -> String {
        if prCount > 0 {
            let prLabel = prCount == 1 ? "1 PR" : "\(prCount) PRs"
            if durationText.isEmpty || durationText == "—" {
                return prLabel
            }
            return "\(durationText) · \(prLabel)"
        }
        return durationText
    }

    static func accessibilitySummary(
        workoutName: String,
        dateText: String,
        setCount: Int,
        primaryMetric: String,
        secondaryMetric: String
    ) -> String {
        var parts = [workoutName, dateText, "\(setCount) sets"]
        if !primaryMetric.isEmpty, primaryMetric != "—" {
            parts.append(primaryMetric)
        }
        if !secondaryMetric.isEmpty, secondaryMetric != "—" {
            parts.append(secondaryMetric)
        }
        return parts.joined(separator: ", ")
    }
}

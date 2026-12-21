//
//  HistorySessionRowPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct HistorySessionRowPresentationTests {
    @Test func trailingPrimary_prefersVolumeWhenPresent() {
        #expect(
            HistorySessionRowPresentation.trailingPrimaryMetric(
                volume: 1200,
                volumeText: "1.2k lb·rep",
                durationSeconds: 2400,
                durationText: "40m"
            ) == "1.2k lb·rep"
        )
    }

    @Test func trailingPrimary_fallsBackToDurationWhenVolumeIsZero() {
        #expect(
            HistorySessionRowPresentation.trailingPrimaryMetric(
                volume: 0,
                volumeText: "0 lb·rep",
                durationSeconds: 1800,
                durationText: "30m"
            ) == "30m"
        )
    }

    @Test func trailingSecondary_includesPRCount() {
        #expect(
            HistorySessionRowPresentation.trailingSecondaryMetric(
                volume: 1200,
                durationText: "45m",
                prCount: 0
            ) == "45m"
        )
        #expect(
            HistorySessionRowPresentation.trailingSecondaryMetric(
                volume: 1200,
                durationText: "45m",
                prCount: 1
            ) == "45m · 1 PR"
        )
        #expect(
            HistorySessionRowPresentation.trailingSecondaryMetric(
                volume: 1200,
                durationText: "45m",
                prCount: 3
            ) == "45m · 3 PRs"
        )
    }

    @Test func trailingSecondary_omitsDurationWhenPrimaryAlreadyShowsIt() {
        #expect(
            HistorySessionRowPresentation.trailingSecondaryMetric(
                volume: 0,
                durationText: "30m",
                prCount: 0
            ) == ""
        )
        #expect(
            HistorySessionRowPresentation.trailingSecondaryMetric(
                volume: 0,
                durationText: "30m",
                prCount: 2
            ) == "2 PRs"
        )
    }

    @Test func accessibilitySummary_joinsVisibleMetrics() {
        let summary = HistorySessionRowPresentation.accessibilitySummary(
            workoutName: "Push A",
            dateText: "Dec 21, 2026 at 6:12 PM",
            setCount: 12,
            primaryMetric: "8.4k lb·rep",
            secondaryMetric: "48m · 2 PRs"
        )
        #expect(summary.contains("Push A"))
        #expect(summary.contains("12 sets"))
        #expect(summary.contains("8.4k lb·rep"))
        #expect(summary.contains("2 PRs"))
        #expect(!summary.contains("Yesterday"))
    }

    @Test func accessibilitySummary_includesYesterdayCaption() {
        let summary = HistorySessionRowPresentation.accessibilitySummary(
            workoutName: "Push A",
            dateText: "Dec 20, 2026 at 6:12 PM",
            setCount: 12,
            primaryMetric: "8.4k lb·rep",
            secondaryMetric: "48m",
            yesterdayCaption: "Yesterday"
        )
        #expect(summary.hasPrefix("Push A, Yesterday,"))
    }
}

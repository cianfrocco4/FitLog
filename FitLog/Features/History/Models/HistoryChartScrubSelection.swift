//
//  HistoryChartScrubSelection.swift
//  FitLog
//
//  Pure point-selection mapping for Robinhood-style History chart scrubbing.
//  Views convert touch or VoiceOver steps through these helpers so nearest-point
//  clamping, haptic gating, and timeframe resets stay testable.
//

import CoreGraphics
import Foundation

enum HistoryChartScrubStep: Equatable, Sendable {
    case increment
    case decrement
}

enum HistoryChartScrubSelection {
    /// Maps a chart date onto the nearest sample. Empty series return `nil`.
    /// Dates before the first sample or after the last sample clamp to that end.
    static func nearestIndex(for date: Date, in dates: [Date]) -> Int? {
        guard !dates.isEmpty else { return nil }
        if dates.count == 1 { return 0 }

        if date <= dates[0] { return 0 }
        if date >= dates[dates.count - 1] { return dates.count - 1 }

        var bestIndex = 0
        var bestDelta = abs(dates[0].timeIntervalSince(date))
        for index in 1..<dates.count {
            let delta = abs(dates[index].timeIntervalSince(date))
            if delta < bestDelta {
                bestIndex = index
                bestDelta = delta
            }
        }
        return bestIndex
    }

    /// Maps a plot x-position onto the nearest evenly spaced sample index.
    /// Out-of-bounds x values clamp to the first or last point.
    static func nearestIndex(x: Double, plotWidth: Double, count: Int) -> Int? {
        guard count > 0, plotWidth > 0, x.isFinite, plotWidth.isFinite else { return nil }
        if count == 1 { return 0 }
        let clampedX = min(max(x, 0), plotWidth)
        let fraction = clampedX / plotWidth
        let raw = fraction * Double(count - 1)
        return clampedIndex(Int(raw.rounded()), count: count)
    }

    static func clampedIndex(_ index: Int, count: Int) -> Int? {
        guard count > 0 else { return nil }
        return min(max(index, 0), count - 1)
    }

    /// VoiceOver swipe up / down. Idle increment starts at the first point;
    /// idle decrement starts at the last. Bounds do not wrap.
    static func steppedIndex(
        from current: Int?,
        count: Int,
        step: HistoryChartScrubStep
    ) -> Int? {
        guard count > 0 else { return nil }
        switch step {
        case .increment:
            guard let current else { return 0 }
            return min(current + 1, count - 1)
        case .decrement:
            guard let current else { return count - 1 }
            return max(current - 1, 0)
        }
    }

    /// Light selection haptics fire only when the snapped index actually changes
    /// onto a real sample. Same-point drags and finger-lift clears stay silent.
    static func shouldFireSelectionHaptic(previousIndex: Int?, newIndex: Int?) -> Bool {
        guard let newIndex else { return false }
        return previousIndex != newIndex
    }

    /// Horizontal travel must dominate before a drag becomes a scrub, so the
    /// parent List can keep vertical scrolling.
    static func isHorizontalScrub(
        translation: CGSize,
        minimumDistance: CGFloat = 8
    ) -> Bool {
        let dx = abs(translation.width)
        let dy = abs(translation.height)
        return dx >= minimumDistance && dx > dy
    }

    /// Timeframe changes drop a stale snapped point from the previous window.
    static func selectionAfterTimeframeChange<Range: Equatable, Selection>(
        previousRange: Range,
        newRange: Range,
        selection: Selection?
    ) -> Selection? {
        previousRange == newRange ? selection : nil
    }

    static func clearedChartSelections() -> (Date?, Date?, Date?, Date?) {
        (nil, nil, nil, nil)
    }
}

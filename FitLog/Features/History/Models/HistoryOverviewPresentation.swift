//
//  HistoryOverviewPresentation.swift
//  FitLog
//
//  Overview timeframe, hero-chart, and Premium-upsell policy. Free users keep
//  the 30-day hero chart; longer ranges open the paywall without collapsing it.
//

import Foundation

enum HistoryOverviewTimeframeTap: Equatable, Sendable {
    case select(HistoryDayRange)
    case presentPaywall(keeping: HistoryDayRange)
}

enum HistoryHeroChartState: Equatable, Sendable {
    case lowData
    case chart
}

enum HistoryOverviewPresentation {
    static let minimumSessionsForHeroChart = 2
    static let defaultRange: HistoryDayRange = HistoryDayRange.defaultRange
    static let pillRanges: [HistoryDayRange] = HistoryDayRange.allCases

    static let lowDataTitle = "Keep logging to see your trend"
    static let lowDataMessage = "Two or more sessions in this range unlock the strength and consistency chart."
    static let subtleUpsellTitle = "Longer ranges and deeper analytics"
    static let subtleUpsellMessage = "Premium adds 3M, 1Y, and All, plus the training heatmap and muscle balance."
    static let subtleUpsellButtonTitle = "See Premium"

    static func isRangeAvailable(_ range: HistoryDayRange, isPremium: Bool) -> Bool {
        HistoryDayRange.allowsSelection(range, isPremium: isPremium)
    }

    /// Free users tapping 3M / 1Y / All keep the current entitled range (usually 30D)
    /// and open the paywall. Premium users apply every pill.
    static func tapDecision(
        tapped: HistoryDayRange,
        current: HistoryDayRange,
        isPremium: Bool
    ) -> HistoryOverviewTimeframeTap {
        if isRangeAvailable(tapped, isPremium: isPremium) {
            return .select(tapped)
        }
        return .presentPaywall(keeping: resolvedRange(selected: current, isPremium: isPremium))
    }

    /// Default range and entitlement-downgrade fallback.
    static func resolvedRange(selected: HistoryDayRange, isPremium: Bool) -> HistoryDayRange {
        HistoryDayRange.effectiveRange(selected: selected, isPremium: isPremium)
    }

    static func heroChartState(sessionCount: Int) -> HistoryHeroChartState {
        sessionCount < minimumSessionsForHeroChart ? .lowData : .chart
    }

    /// The 30-day hero is available on the free tier. Advanced analytics stay gated separately.
    static func showsHeroChartSection(hasAdvancedAnalytics _: Bool) -> Bool {
        true
    }

    /// At most one subtle Overview Premium entry for free users; none for Premium.
    static func subtleUpsellCount(isPremium: Bool) -> Int {
        isPremium ? 0 : 1
    }

    static func showsSubtlePremiumUpsell(isPremium: Bool) -> Bool {
        subtleUpsellCount(isPremium: isPremium) == 1
    }

    /// All-time has no equal-length prior window, so comparison must turn off.
    static func comparePriorPeriodAllowed(for range: HistoryDayRange) -> Bool {
        range.priorWindow() != nil
    }

    static func sanitizedComparePriorPeriod(_ enabled: Bool, range: HistoryDayRange) -> Bool {
        enabled && comparePriorPeriodAllowed(for: range)
    }

    static func pillAccessibilityLabel(for range: HistoryDayRange, isPremium: Bool) -> String {
        if range.requiresPremium && !isPremium {
            return "\(range.menuLabel), Premium"
        }
        return range.menuLabel
    }

    static func pillAccessibilityHint(for range: HistoryDayRange, isPremium: Bool) -> String {
        if range.requiresPremium && !isPremium {
            return "Opens Premium to view \(range.rangeDescription). The 30-day chart stays visible."
        }
        return "Shows History for the \(range.rangeDescription)"
    }

    static func pillAccessibilityIdentifier(for range: HistoryDayRange) -> String {
        switch range {
        case .d30: return "fitlog.history.timeframe.30d"
        case .m3: return "fitlog.history.timeframe.3m"
        case .y1: return "fitlog.history.timeframe.1y"
        case .all: return "fitlog.history.timeframe.all"
        }
    }
}

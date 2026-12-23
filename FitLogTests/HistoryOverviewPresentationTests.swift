//
//  HistoryOverviewPresentationTests.swift
//  FitLogTests
//
//  Free 30-day hero, timeframe tap gating, single Overview upsell, and low-data chart state.
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct HistoryOverviewPresentationTests {

    @Test func rangeAvailability_freeUser_unlocksOnlyThirtyDays() {
        #expect(HistoryOverviewPresentation.isRangeAvailable(.d30, isPremium: false))
        #expect(!HistoryOverviewPresentation.isRangeAvailable(.m3, isPremium: false))
        #expect(!HistoryOverviewPresentation.isRangeAvailable(.y1, isPremium: false))
        #expect(!HistoryOverviewPresentation.isRangeAvailable(.all, isPremium: false))
        #expect(HistoryDayRange.freeTierCases == [.d30])
        #expect(!HistoryDayRange.d30.requiresPremium)
        #expect(HistoryDayRange.m3.requiresPremium)
        #expect(HistoryDayRange.y1.requiresPremium)
        #expect(HistoryDayRange.all.requiresPremium)
    }

    @Test func rangeAvailability_premiumUser_unlocksEveryPill() {
        for range in HistoryOverviewPresentation.pillRanges {
            #expect(HistoryOverviewPresentation.isRangeAvailable(range, isPremium: true))
            #expect(HistoryDayRange.allowsSelection(range, isPremium: true))
        }
        #expect(HistoryOverviewPresentation.pillRanges.map(\.pillLabel) == ["30D", "3M", "1Y", "All"])
    }

    @Test func tapDecision_freeUser_selectsThirtyDaysAndGatesLongerRanges() {
        #expect(
            HistoryOverviewPresentation.tapDecision(tapped: .d30, current: .d30, isPremium: false)
                == .select(.d30)
        )
        #expect(
            HistoryOverviewPresentation.tapDecision(tapped: .m3, current: .d30, isPremium: false)
                == .presentPaywall(keeping: .d30)
        )
        #expect(
            HistoryOverviewPresentation.tapDecision(tapped: .y1, current: .d30, isPremium: false)
                == .presentPaywall(keeping: .d30)
        )
        #expect(
            HistoryOverviewPresentation.tapDecision(tapped: .all, current: .d30, isPremium: false)
                == .presentPaywall(keeping: .d30)
        )
    }

    @Test func tapDecision_premiumUser_selectsEveryRange() {
        #expect(
            HistoryOverviewPresentation.tapDecision(tapped: .d30, current: .d30, isPremium: true)
                == .select(.d30)
        )
        #expect(
            HistoryOverviewPresentation.tapDecision(tapped: .m3, current: .d30, isPremium: true)
                == .select(.m3)
        )
        #expect(
            HistoryOverviewPresentation.tapDecision(tapped: .y1, current: .m3, isPremium: true)
                == .select(.y1)
        )
        #expect(
            HistoryOverviewPresentation.tapDecision(tapped: .all, current: .y1, isPremium: true)
                == .select(.all)
        )
    }

    @Test func defaultRange_isThirtyDays() {
        #expect(HistoryOverviewPresentation.defaultRange == .d30)
        #expect(HistoryDayRange.defaultRange == .d30)
        #expect(HistoryDayRange.freeTierDefault == .d30)
    }

    @Test @MainActor func viewModel_defaultsToThirtyDays() {
        let viewModel = HistoryViewModel()
        #expect(viewModel.dayRange == .d30)
    }

    @Test func entitlementDowngrade_fallsBackToThirtyDays() {
        #expect(HistoryOverviewPresentation.resolvedRange(selected: .m3, isPremium: false) == .d30)
        #expect(HistoryOverviewPresentation.resolvedRange(selected: .y1, isPremium: false) == .d30)
        #expect(HistoryOverviewPresentation.resolvedRange(selected: .all, isPremium: false) == .d30)
        #expect(HistoryOverviewPresentation.resolvedRange(selected: .d30, isPremium: false) == .d30)
        #expect(HistoryOverviewPresentation.resolvedRange(selected: .all, isPremium: true) == .all)
        #expect(
            HistoryOverviewPresentation.tapDecision(tapped: .m3, current: .y1, isPremium: false)
                == .presentPaywall(keeping: .d30)
        )
    }

    @Test func subtleUpsellPolicy_oneForFreeUsers_noneForPremium() {
        #expect(HistoryOverviewPresentation.subtleUpsellCount(isPremium: false) == 1)
        #expect(HistoryOverviewPresentation.showsSubtlePremiumUpsell(isPremium: false))
        #expect(HistoryOverviewPresentation.subtleUpsellCount(isPremium: true) == 0)
        #expect(!HistoryOverviewPresentation.showsSubtlePremiumUpsell(isPremium: true))
        #expect(HistoryOverviewPresentation.subtleUpsellCount(isPremium: false) <= 1)
    }

    @Test func heroChart_isVisibleWithoutAdvancedAnalytics() {
        #expect(HistoryOverviewPresentation.showsHeroChartSection(hasAdvancedAnalytics: false))
        #expect(HistoryOverviewPresentation.showsHeroChartSection(hasAdvancedAnalytics: true))
    }

    @Test func heroChartState_lowDataBelowTwoSessions() {
        #expect(HistoryOverviewPresentation.heroChartState(sessionCount: 0) == .lowData)
        #expect(HistoryOverviewPresentation.heroChartState(sessionCount: 1) == .lowData)
        #expect(HistoryOverviewPresentation.heroChartState(sessionCount: 2) == .chart)
        #expect(HistoryOverviewPresentation.heroChartState(sessionCount: 8) == .chart)
        #expect(HistoryOverviewPresentation.minimumSessionsForHeroChart == 2)
        #expect(!HistoryOverviewPresentation.lowDataTitle.isEmpty)
        #expect(HistoryOverviewPresentation.lowDataMessage.localizedCaseInsensitiveContains("two"))
    }

    @Test func freeHeroChart_includesSessionsInsideThirtyDays() {
        let now = Date()
        let cutoff = HistoryDayRange.d30.cutoff(from: now)
        let inside = now.addingTimeInterval(-10 * 86400)
        let outside = now.addingTimeInterval(-40 * 86400)
        #expect(inside >= cutoff)
        #expect(outside < cutoff)
        #expect(HistoryDayRange.m3.cutoff(from: now) < cutoff)
        #expect(HistoryDayRange.all.cutoff(from: now) == .distantPast)
        #expect(HistoryDayRange.all.priorWindow(from: now) == nil)
    }

    @Test func allTimeRange_turnsOffPriorPeriodComparison() {
        #expect(HistoryOverviewPresentation.comparePriorPeriodAllowed(for: .d30))
        #expect(HistoryOverviewPresentation.comparePriorPeriodAllowed(for: .m3))
        #expect(HistoryOverviewPresentation.comparePriorPeriodAllowed(for: .y1))
        #expect(!HistoryOverviewPresentation.comparePriorPeriodAllowed(for: .all))
        #expect(HistoryOverviewPresentation.sanitizedComparePriorPeriod(true, range: .d30))
        #expect(!HistoryOverviewPresentation.sanitizedComparePriorPeriod(true, range: .all))
        #expect(!HistoryOverviewPresentation.sanitizedComparePriorPeriod(false, range: .d30))
    }
}

//
//  HistoryDayRangeTests.swift
//  FitLogTests
//

import Testing
@testable import FitLog

struct HistoryDayRangeTests {

    @Test func freeUserEffectiveRange_clampsPremiumSelectionToThirtyDays() {
        #expect(HistoryDayRange.effectiveRange(selected: .m3, isPremium: false) == .d30)
        #expect(HistoryDayRange.effectiveRange(selected: .y1, isPremium: false) == .d30)
        #expect(HistoryDayRange.effectiveRange(selected: .all, isPremium: false) == .d30)
    }

    @Test func freeUserEffectiveRange_keepsThirtyDaySelection() {
        #expect(HistoryDayRange.effectiveRange(selected: .d30, isPremium: false) == .d30)
    }

    @Test func premiumUserEffectiveRange_preservesSelection() {
        #expect(HistoryDayRange.effectiveRange(selected: .m3, isPremium: true) == .m3)
        #expect(HistoryDayRange.effectiveRange(selected: .y1, isPremium: true) == .y1)
        #expect(HistoryDayRange.effectiveRange(selected: .all, isPremium: true) == .all)
    }
}

//
//  HistoryPremiumUpsellAccessibilityTests.swift
//  FitLogTests
//

import Testing
@testable import FitLog

struct HistoryPremiumUpsellAccessibilityTests {

    @Test func unlockLabel_describesSingleOverviewEntry() {
        #expect(
            HistoryPremiumUpsellAccessibility.unlockLabel(for: .overviewPremium)
                == "See Premium for longer History ranges and deeper analytics"
        )
    }

    @Test func unlockHint_describesLongerRangesAndAnalytics() {
        let hint = HistoryPremiumUpsellAccessibility.unlockHint(for: .overviewPremium)
        #expect(hint.localizedCaseInsensitiveContains("3 month"))
        #expect(hint.localizedCaseInsensitiveContains("heatmap"))
        #expect(hint.localizedCaseInsensitiveContains("advanced analytics"))
    }
}

//
//  HomeWeekInReviewPolicyTests.swift
//  FitLogTests
//

import Testing
@testable import FitLog

@Suite struct HomeWeekInReviewPolicyTests {
    @Test func zeroSessions_hidesWeekInReviewAndBlocksInsightGeneration() {
        #expect(!HomeWeekInReviewPolicy.shouldShow(sessionsThisWeek: 0))
        #expect(!HomeWeekInReviewPolicy.shouldGenerateInsight(sessionsThisWeek: 0))
    }

    @Test func oneOrMoreSessions_showsCollapsedWeekInReview() {
        #expect(HomeWeekInReviewPolicy.shouldShow(sessionsThisWeek: 1))
        #expect(HomeWeekInReviewPolicy.shouldGenerateInsight(sessionsThisWeek: 1))
        #expect(HomeWeekInReviewPolicy.collapsedSubtitle(sessionsThisWeek: 1, setsThisWeek: 12) == "1 workout · 12 sets")
        #expect(HomeWeekInReviewPolicy.collapsedSubtitle(sessionsThisWeek: 3, setsThisWeek: 40) == "3 workouts · 40 sets")
    }

    @Test func cappedNarrative_truncatesLongEssays() {
        let essay = String(repeating: "Zero-Base Week needs a long recovery essay. ", count: 12)
        let capped = HomeWeekInReviewPolicy.cappedNarrative(essay)
        #expect(capped.count <= HomeWeekInReviewPolicy.narrativeCharacterCap + 1)
        #expect(capped.hasSuffix("…"))
        #expect(HomeWeekInReviewPolicy.cappedItems(["a", "b", "c", "d"]) == ["a", "b"])
    }
}

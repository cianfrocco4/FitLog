//
//  PremiumGatingSmokeTests.swift
//  FitLogTests
//

import Testing
@testable import FitLog

struct PremiumGatingSmokeTests {

    @Test func freeUser_coachFeature_isLocked() {
        #expect(!EntitlementStore.grantsAccess(isPremium: false, to: .aiCoach))
        #expect(!EntitlementStore.grantsAccess(isPremium: false, to: .aiProgramGeneration))
    }

    @Test func freeUser_historyAnalyticsAndExport_areLocked() {
        #expect(!EntitlementStore.grantsAccess(isPremium: false, to: .unlimitedHistory))
        #expect(!EntitlementStore.grantsAccess(isPremium: false, to: .advancedAnalytics))
        #expect(!EntitlementStore.grantsAccess(isPremium: false, to: .dataExport))
        #expect(!EntitlementStore.grantsAccess(isPremium: false, to: .readinessTrends))
    }

    @Test func premiumFeature_requiredTier_isPremium() {
        #expect(PremiumFeature.aiCoach.requiredTier == .premium)
        #expect(PremiumFeature.readinessTrends.requiredTier == .premium)
        #expect(PremiumFeature.unlimitedHistory.requiredTier == .premium)
        #expect(PremiumFeature.advancedAnalytics.requiredTier == .premium)
        #expect(PremiumFeature.dataExport.requiredTier == .premium)
    }

    @Test @MainActor func premiumUser_hasAccessWhenFlagSet() {
        let store = EntitlementStore()
        store.setPremiumForTesting(true)
        #expect(store.isPremium)
        #expect(EntitlementStore.grantsAccess(isPremium: store.isPremium, to: .aiCoach))
        #expect(EntitlementStore.grantsAccess(isPremium: store.isPremium, to: .unlimitedHistory))
        #expect(EntitlementStore.grantsAccess(isPremium: store.isPremium, to: .dataExport))
    }

    @Test func freeTierDayRanges_onlyIncludeThirtyDays() {
        #expect(HistoryDayRange.freeTierCases == [.d30])
        #expect(!HistoryDayRange.d30.requiresPremium)
        #expect(HistoryDayRange.m3.requiresPremium)
        #expect(HistoryDayRange.y1.requiresPremium)
        #expect(HistoryDayRange.all.requiresPremium)
    }

    @Test func freeUser_proposedPremiumRanges_areRejectedWithoutMutationSemantics() {
        #expect(HistoryDayRange.allowsSelection(.d30, isPremium: false))
        #expect(!HistoryDayRange.allowsSelection(.m3, isPremium: false))
        #expect(!HistoryDayRange.allowsSelection(.y1, isPremium: false))
        #expect(!HistoryDayRange.allowsSelection(.all, isPremium: false))
        #expect(HistoryDayRange.allowsSelection(.m3, isPremium: true))

        #expect(ExerciseHistoryDataScope.allowsSelection(.selectedRange, isPremium: false))
        #expect(!ExerciseHistoryDataScope.allowsSelection(.allTime, isPremium: false))
        #expect(ExerciseHistoryDataScope.allowsSelection(.allTime, isPremium: true))

        #expect(PremiumGatedSelection.shouldApply(requiresPremium: true, hasPremiumAccess: false) == false)
        #expect(PremiumGatedSelection.shouldApply(requiresPremium: true, hasPremiumAccess: true))
        #expect(PremiumGatedSelection.shouldApply(requiresPremium: false, hasPremiumAccess: false))
    }

    @Test func freeUser_comparePriorPeriod_requiresAdvancedAnalytics() {
        #expect(!EntitlementStore.grantsAccess(isPremium: false, to: .advancedAnalytics))
        #expect(EntitlementStore.grantsAccess(isPremium: true, to: .advancedAnalytics))
        // History Compare uses advancedAnalytics (not unlimitedHistory) for the paywall trigger.
        #expect(PremiumFeature.advancedAnalytics.displayTitle == "Advanced Analytics")
    }
}

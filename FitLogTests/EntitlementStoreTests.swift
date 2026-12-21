//
//  EntitlementStoreTests.swift
//  FitLogTests
//

import Foundation
import SwiftUI
import Testing
@testable import FitLog

struct EntitlementStoreTests {

    @Test func grantsAccess_freeUser_deniesPremiumFeatures() {
        #expect(!EntitlementStore.grantsAccess(isPremium: false, to: .aiCoach))
        #expect(!EntitlementStore.grantsAccess(isPremium: false, to: .readinessTrends))
        #expect(!EntitlementStore.grantsAccess(isPremium: false, to: .dataExport))
    }

    @Test func grantsAccess_premiumUser_grantsAllFeatures() {
        for feature in PremiumFeature.allCases {
            #expect(EntitlementStore.grantsAccess(isPremium: true, to: feature))
        }
    }

    @Test @MainActor func isPremiumFlag_reflectsTestingOverride() {
        let store = EntitlementStore()
        store.setPremiumForTesting(false)
        #expect(!store.isPremium)
        #expect(!store.premiumDetails.isActive)
        store.setPremiumForTesting(true)
        #expect(store.isPremium)
        #expect(store.premiumDetails.isActive)
        #expect(store.premiumDetails.willRenew)
    }

    @Test func premiumAccessDetails_inactiveDefault() {
        let details = PremiumAccessDetails.inactive
        #expect(!details.isActive)
        #expect(!details.willRenew)
        #expect(details.expirationDate == nil)
        #expect(!details.isPromotional)
        #expect(!details.isInTrialPeriod)
        #expect(details.trialExpirationDate == nil)
    }

    @Test func premiumAccessDetails_legacyInitializer_defaultsTrialFieldsOff() {
        let details = PremiumAccessDetails(
            isActive: true,
            willRenew: true,
            expirationDate: nil,
            isPromotional: false
        )
        #expect(details.isActive)
        #expect(!details.isInTrialPeriod)
        #expect(details.trialExpirationDate == nil)
    }

    @Test func premiumAccessDetails_trialFactory_populatesExpirationOnlyDuringTrial() {
        let expiration = Date(timeIntervalSince1970: 1_800_100_000)
        let trial = PremiumAccessDetails.make(
            isActive: true,
            willRenew: true,
            expirationDate: expiration,
            isPromotional: false,
            periodTypeIsTrial: true
        )
        #expect(trial.isInTrialPeriod)
        #expect(trial.trialExpirationDate == expiration)

        let paid = PremiumAccessDetails.make(
            isActive: true,
            willRenew: true,
            expirationDate: expiration,
            isPromotional: false,
            periodTypeIsTrial: false
        )
        #expect(!paid.isInTrialPeriod)
        #expect(paid.trialExpirationDate == nil)

        let promo = PremiumAccessDetails.make(
            isActive: true,
            willRenew: false,
            expirationDate: expiration,
            isPromotional: true,
            periodTypeIsTrial: true
        )
        #expect(!promo.isInTrialPeriod)
        #expect(promo.trialExpirationDate == nil)
    }

    @Test func premiumAccessDetails_explicitTrialFlagWithoutDate_fallsBackToExpiration() {
        let expiration = Date(timeIntervalSince1970: 1_800_200_000)
        let details = PremiumAccessDetails(
            isActive: true,
            willRenew: false,
            expirationDate: expiration,
            isPromotional: false,
            isInTrialPeriod: true
        )
        #expect(details.isInTrialPeriod)
        #expect(details.trialExpirationDate == expiration)
        #expect(!details.willRenew)
    }

    @Test func paywallGateLogic_freeUser_blocksCoach() {
        let allowed = EntitlementStore.grantsAccess(isPremium: false, to: .aiCoach)
        #expect(!allowed)
    }
}

//
//  TrialConversionDetectorTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct TrialConversionDetectorTests {

    @Test func convertsOnlyTrialToActiveNormalPaid() {
        let convertedAt = Date(timeIntervalSince1970: 1_800_200_000)
        let observation = TrialConversionDetector.observation(
            previousWasTrial: true,
            previousProductID: RevenueCatConfig.monthlyProductID,
            isActive: true,
            periodKind: .normal,
            isPromotional: false,
            productID: RevenueCatConfig.monthlyProductID,
            convertedAt: convertedAt
        )
        #expect(observation?.convertedAt == convertedAt)
        #expect(observation?.dedupeKey == "trial_convert|\(RevenueCatConfig.monthlyProductID)|2027-01-17")
    }

    @Test func ignoresIntroPromoInactiveAndStillTrial() {
        let convertedAt = Date(timeIntervalSince1970: 1_800_200_000)
        #expect(
            TrialConversionDetector.observation(
                previousWasTrial: false,
                previousProductID: RevenueCatConfig.monthlyProductID,
                isActive: true,
                periodKind: .normal,
                isPromotional: false,
                productID: RevenueCatConfig.monthlyProductID,
                convertedAt: convertedAt
            ) == nil
        )
        #expect(
            TrialConversionDetector.observation(
                previousWasTrial: true,
                previousProductID: RevenueCatConfig.monthlyProductID,
                isActive: true,
                periodKind: .trial,
                isPromotional: false,
                productID: RevenueCatConfig.monthlyProductID,
                convertedAt: convertedAt
            ) == nil
        )
        #expect(
            TrialConversionDetector.observation(
                previousWasTrial: true,
                previousProductID: RevenueCatConfig.monthlyProductID,
                isActive: true,
                periodKind: .intro,
                isPromotional: false,
                productID: RevenueCatConfig.monthlyProductID,
                convertedAt: convertedAt
            ) == nil
        )
        #expect(
            TrialConversionDetector.observation(
                previousWasTrial: true,
                previousProductID: RevenueCatConfig.monthlyProductID,
                isActive: true,
                periodKind: .normal,
                isPromotional: true,
                productID: RevenueCatConfig.monthlyProductID,
                convertedAt: convertedAt
            ) == nil
        )
        #expect(
            TrialConversionDetector.observation(
                previousWasTrial: true,
                previousProductID: RevenueCatConfig.monthlyProductID,
                isActive: false,
                periodKind: .normal,
                isPromotional: false,
                productID: RevenueCatConfig.monthlyProductID,
                convertedAt: convertedAt
            ) == nil
        )
        #expect(
            TrialConversionDetector.observation(
                previousWasTrial: true,
                previousProductID: RevenueCatConfig.monthlyProductID,
                isActive: true,
                periodKind: .normal,
                isPromotional: false,
                productID: "rc_promo_premium",
                convertedAt: convertedAt
            ) == nil
        )
    }

    @Test func unknownProduct_collapsesToSubscriptionToken() {
        let convertedAt = Date(timeIntervalSince1970: 1_800_200_000)
        let observation = TrialConversionDetector.observation(
            previousWasTrial: true,
            previousProductID: "user@example.com",
            isActive: true,
            periodKind: .normal,
            isPromotional: false,
            productID: "user@example.com",
            convertedAt: convertedAt
        )
        #expect(observation?.dedupeKey.hasPrefix("trial_convert|subscription|") == true)
        #expect(observation?.dedupeKey.contains("user@example.com") == false)
    }

    @Test @MainActor func memoryStore_clearsWhenTrialExpiresWithoutConversion() {
        let suite = "fitlog.tests.trialMemory.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = TrialPeriodMemoryStore(defaults: defaults)
        let expiration = Date(timeIntervalSince1970: 1_800_300_000)
        store.record(
            isActive: true,
            isInTrialPeriod: true,
            isPromotional: false,
            productID: RevenueCatConfig.annualProductID,
            expirationDate: expiration
        )
        #expect(store.snapshot?.wasInTrial == true)
        #expect(store.snapshot?.productToken == RevenueCatConfig.annualProductID)

        store.record(
            isActive: false,
            isInTrialPeriod: false,
            isPromotional: false,
            productID: RevenueCatConfig.annualProductID,
            expirationDate: expiration
        )
        #expect(store.snapshot == nil)
    }
}

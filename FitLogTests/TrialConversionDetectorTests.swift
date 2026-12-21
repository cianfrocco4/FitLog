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

    @Test func mismatchedFingerprintOrIdentitySwitch_isNotAConversion() {
        let convertedAt = Date(timeIntervalSince1970: 1_800_200_000)
        let trialStart = Date(timeIntervalSince1970: 1_800_000_000)
        let otherStart = Date(timeIntervalSince1970: 1_800_050_000)
        let fingerprint = TrialPurchaseFingerprint.make(
            productID: RevenueCatConfig.monthlyProductID,
            originalPurchaseDate: trialStart
        )
        let otherFingerprint = TrialPurchaseFingerprint.make(
            productID: RevenueCatConfig.monthlyProductID,
            originalPurchaseDate: otherStart
        )
        #expect(fingerprint != nil)
        #expect(fingerprint != otherFingerprint)
        #expect(fingerprint?.contains("rcanonymous") == false)
        #expect(
            TrialPurchaseFingerprint.make(
                productID: RevenueCatConfig.monthlyProductID,
                originalPurchaseDate: trialStart
            ) == fingerprint
        )
        #expect(
            TrialPurchaseFingerprint.make(
                productID: RevenueCatConfig.monthlyProductID,
                originalPurchaseDate: nil
            ) == nil
        )

        #expect(
            TrialConversionDetector.observation(
                previousWasTrial: true,
                previousProductID: RevenueCatConfig.monthlyProductID,
                previousFingerprint: fingerprint,
                currentFingerprint: otherFingerprint,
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
                previousFingerprint: fingerprint,
                currentFingerprint: otherFingerprint,
                isActive: true,
                periodKind: .normal,
                isPromotional: false,
                productID: RevenueCatConfig.monthlyProductID,
                convertedAt: convertedAt,
                identityChanged: true
            ) == nil
        )
        #expect(
            TrialConversionDetector.observation(
                previousWasTrial: true,
                previousProductID: RevenueCatConfig.annualProductID,
                previousFingerprint: fingerprint,
                currentFingerprint: fingerprint,
                isActive: true,
                periodKind: .normal,
                isPromotional: false,
                productID: RevenueCatConfig.monthlyProductID,
                convertedAt: convertedAt
            ) == nil
        )

        let matched = TrialConversionDetector.observation(
            previousWasTrial: true,
            previousProductID: RevenueCatConfig.monthlyProductID,
            previousFingerprint: fingerprint,
            currentFingerprint: fingerprint,
            isActive: true,
            periodKind: .normal,
            isPromotional: false,
            productID: RevenueCatConfig.monthlyProductID,
            convertedAt: convertedAt
        )
        #expect(matched != nil)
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
        let started = Date(timeIntervalSince1970: 1_800_000_000)
        let expiration = Date(timeIntervalSince1970: 1_800_300_000)
        let fingerprint = TrialPurchaseFingerprint.make(
            productID: RevenueCatConfig.annualProductID,
            originalPurchaseDate: started
        )!
        store.record(
            fingerprint: fingerprint,
            isActive: true,
            isInTrialPeriod: true,
            isPromotional: false,
            productID: RevenueCatConfig.annualProductID,
            expirationDate: expiration
        )
        #expect(store.snapshot(for: fingerprint)?.wasInTrial == true)
        #expect(store.snapshot(for: fingerprint)?.productToken == RevenueCatConfig.annualProductID)

        store.record(
            fingerprint: fingerprint,
            isActive: false,
            isInTrialPeriod: false,
            isPromotional: false,
            productID: RevenueCatConfig.annualProductID,
            expirationDate: expiration
        )
        #expect(store.snapshot(for: fingerprint)?.wasInTrial == false)
    }

    @Test @MainActor func memoryStore_accountSwitchDoesNotClobberAnotherTrial() {
        let suite = "fitlog.tests.trialMemorySwitch.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = TrialPeriodMemoryStore(defaults: defaults)
        let firstStart = Date(timeIntervalSince1970: 1_800_000_000)
        let secondStart = Date(timeIntervalSince1970: 1_800_080_000)
        let expiration = Date(timeIntervalSince1970: 1_800_300_000)
        let first = TrialPurchaseFingerprint.make(
            productID: RevenueCatConfig.monthlyProductID,
            originalPurchaseDate: firstStart
        )!
        let second = TrialPurchaseFingerprint.make(
            productID: RevenueCatConfig.annualProductID,
            originalPurchaseDate: secondStart
        )!

        store.record(
            fingerprint: first,
            isActive: true,
            isInTrialPeriod: true,
            isPromotional: false,
            productID: RevenueCatConfig.monthlyProductID,
            expirationDate: expiration
        )
        store.record(
            fingerprint: second,
            isActive: true,
            isInTrialPeriod: false,
            isPromotional: false,
            productID: RevenueCatConfig.annualProductID,
            expirationDate: expiration.addingTimeInterval(300 * 24 * 3_600)
        )

        #expect(store.snapshot(for: first)?.wasInTrial == true)
        #expect(store.snapshot(for: second)?.wasInTrial == false)

        store.record(
            fingerprint: second,
            isActive: false,
            isInTrialPeriod: false,
            isPromotional: false,
            productID: RevenueCatConfig.annualProductID,
            expirationDate: nil
        )
        #expect(store.snapshot(for: first)?.wasInTrial == true)
        #expect(store.snapshot(for: second)?.wasInTrial == false)
    }
}

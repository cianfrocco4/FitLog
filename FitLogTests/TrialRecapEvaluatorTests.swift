//
//  TrialRecapEvaluatorTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct TrialRecapEvaluatorTests {

    @Test func beforeWindow_hidesRecap() {
        let expiration = date(hoursFromNow: 48.1)
        let result = evaluate(expiration: expiration, willRenew: true)
        #expect(result == .hidden(.beforeWindow))
    }

    @Test func exactlyFortyEightHours_isInsideWindow() {
        let expiration = date(hoursFromNow: 48)
        let result = evaluate(expiration: expiration, willRenew: true)
        let presentation = result.presentation
        #expect(presentation?.hoursRemaining == 48)
        #expect(presentation?.copyKind == .renewingWillCharge)
        #expect(presentation?.mayMentionUpcomingCharge == true)
    }

    @Test func insideWindow_presentsRenewingTrial() {
        let expiration = date(hoursFromNow: 12)
        let result = evaluate(expiration: expiration, willRenew: true)
        #expect(result.shouldPresent)
        #expect(result.presentation?.willRenew == true)
        #expect(result.presentation?.copyKind == .renewingWillCharge)
    }

    @Test func cancelledTrial_presentsWithoutChargeCopy() {
        let expiration = date(hoursFromNow: 10)
        let result = evaluate(expiration: expiration, willRenew: false)
        #expect(result.shouldPresent)
        #expect(result.presentation?.willRenew == false)
        #expect(result.presentation?.copyKind == .cancelledAccessEnds)
        #expect(result.presentation?.mayMentionUpcomingCharge == false)
    }

    @Test func expiredTrial_isHidden() {
        #expect(evaluate(expiration: date(hoursFromNow: 0), willRenew: true) == .hidden(.expired))
        #expect(evaluate(expiration: date(hoursFromNow: -1), willRenew: true) == .hidden(.expired))
    }

    @Test func alreadyShown_isHiddenOncePerTrial() {
        let expiration = date(hoursFromNow: 20)
        let first = evaluate(expiration: expiration, willRenew: true, alreadyShown: false)
        #expect(first.shouldPresent)
        let second = evaluate(expiration: expiration, willRenew: true, alreadyShown: true)
        #expect(second == .hidden(.alreadyShown))
    }

    @Test func paidOrInactive_isNotInTrial() {
        let expiration = date(hoursFromNow: 12)
        let paid = PremiumAccessDetails.make(
            isActive: true,
            willRenew: true,
            expirationDate: expiration,
            isPromotional: false,
            periodTypeIsTrial: false
        )
        #expect(
            TrialRecapEvaluator.evaluate(
                details: paid,
                productID: RevenueCatConfig.monthlyProductID,
                policy: .standard(now: now),
                alreadyShown: false
            ) == .hidden(.notInTrial)
        )
        #expect(
            TrialRecapEvaluator.evaluate(
                details: .inactive,
                productID: RevenueCatConfig.monthlyProductID,
                policy: .standard(now: now),
                alreadyShown: false
            ) == .hidden(.notInTrial)
        )
    }

    @Test func promotionalTrialFlag_isHidden() {
        let details = PremiumAccessDetails(
            isActive: true,
            willRenew: false,
            expirationDate: date(hoursFromNow: 12),
            isPromotional: true,
            isInTrialPeriod: true,
            trialExpirationDate: date(hoursFromNow: 12)
        )
        #expect(
            TrialRecapEvaluator.evaluate(
                details: details,
                productID: RevenueCatConfig.monthlyProductID,
                policy: .standard(now: now),
                alreadyShown: false
            ) == .hidden(.promotional)
        )
    }

    @Test func sandboxPolicy_opensAWiderWindow() {
        let expiration = date(hoursFromNow: 72)
        let standard = evaluate(expiration: expiration, willRenew: true)
        #expect(standard == .hidden(.beforeWindow))
        let sandbox = TrialRecapEvaluator.evaluate(
            details: trialDetails(expiration: expiration, willRenew: true),
            productID: RevenueCatConfig.annualProductID,
            policy: .sandboxQA(now: now),
            alreadyShown: false
        )
        #expect(sandbox.shouldPresent)
    }

    @Test func missingExpiration_isHidden() {
        let details = PremiumAccessDetails(
            isActive: true,
            willRenew: true,
            expirationDate: nil,
            isPromotional: false,
            isInTrialPeriod: true,
            trialExpirationDate: nil
        )
        #expect(
            TrialRecapEvaluator.evaluate(
                details: details,
                productID: RevenueCatConfig.monthlyProductID,
                policy: .standard(now: now),
                alreadyShown: false
            ) == .hidden(.missingExpiration)
        )
    }

    @Test @MainActor func dedupeStore_keysByProductAndExpirationWithoutPII() {
        let suite = "fitlog.tests.recap.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = TrialRecapDedupeStore(defaults: defaults)
        let expiration = date(hoursFromNow: 24)
        #expect(!store.hasShown(productID: RevenueCatConfig.monthlyProductID, expirationDate: expiration))
        store.markShown(productID: RevenueCatConfig.monthlyProductID, expirationDate: expiration)
        #expect(store.hasShown(productID: RevenueCatConfig.monthlyProductID, expirationDate: expiration))
        #expect(!store.hasShown(productID: RevenueCatConfig.annualProductID, expirationDate: expiration))

        let later = expiration.addingTimeInterval(60)
        #expect(!store.hasShown(productID: RevenueCatConfig.monthlyProductID, expirationDate: later))

        let leaked = TrialRecapDedupeKey.make(productID: "user@example.com", expirationDate: expiration)
        #expect(leaked.hasPrefix("recap|subscription|"))
        #expect(!leaked.contains("user@example.com"))
        #expect(!AnalyticsPrivacy.containsDisallowedContent(leaked))

        let persisted = defaults.stringArray(forKey: TrialRecapDedupeStore.storageKey) ?? []
        #expect(persisted.count == 1)
        #expect(persisted[0].contains(RevenueCatConfig.monthlyProductID))

        let details = trialDetails(expiration: expiration, willRenew: true)
        let first = TrialRecapEvaluator.evaluate(
            details: details,
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now),
            store: store
        )
        #expect(first == .hidden(.alreadyShown))
    }

    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func date(hoursFromNow hours: Double) -> Date {
        now.addingTimeInterval(hours * 3_600)
    }

    private func trialDetails(expiration: Date, willRenew: Bool) -> PremiumAccessDetails {
        PremiumAccessDetails.make(
            isActive: true,
            willRenew: willRenew,
            expirationDate: expiration,
            isPromotional: false,
            periodTypeIsTrial: true
        )
    }

    private func evaluate(
        expiration: Date,
        willRenew: Bool,
        alreadyShown: Bool = false
    ) -> TrialRecapEvaluation {
        TrialRecapEvaluator.evaluate(
            details: trialDetails(expiration: expiration, willRenew: willRenew),
            productID: RevenueCatConfig.monthlyProductID,
            policy: .standard(now: now),
            alreadyShown: alreadyShown
        )
    }
}

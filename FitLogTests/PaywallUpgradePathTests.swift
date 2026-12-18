//
//  PaywallUpgradePathTests.swift
//  FitLogTests
//
//  Annual default, live-price fallback, upgrade visibility, and paywall source funnel.
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct PaywallPlanPresentationTests {

    @Test func defaultSelectionIsAnnualWithListPriceFallbackAndTrial() {
        let plans = PaywallPlanPresentation.resolvedPlans(livePrices: [])
        #expect(plans.map(\.period) == [.annual, .monthly])
        #expect(plans.map(\.productID) == [
            RevenueCatConfig.annualProductID,
            RevenueCatConfig.monthlyProductID
        ])
        #expect(PaywallPlanPresentation.defaultProductID == RevenueCatConfig.annualProductID)
        #expect(PaywallPlanPresentation.defaultPeriod == .annual)
        #expect(plans[0].productID == PaywallPlanPresentation.defaultProductID)
        #expect(plans[0].priceLine == "$49.99/yr")
        #expect(plans[0].trialLine == PaywallPlanPresentation.trialFallback)
        #expect(plans[1].priceLine == "$5.99/mo")
        #expect(plans[1].trialLine == "14-day free trial")
        #expect(plans.allSatisfy { $0.usesLivePrice == false })
    }

    @Test func livePriceReplacesFallbackAndStoreKitBeatsRevenueCat() {
        let merged = PaywallPlanPresentation.mergePrices(
            storeKit: [
                PaywallPriceInput(
                    productID: RevenueCatConfig.annualProductID,
                    displayPrice: "$44.99",
                    freeTrialDays: 14
                )
            ],
            revenueCat: [
                PaywallPriceInput(
                    productID: RevenueCatConfig.annualProductID,
                    displayPrice: "$49.99",
                    freeTrialDays: 7
                ),
                PaywallPriceInput(
                    productID: RevenueCatConfig.monthlyProductID,
                    displayPrice: "€6.99",
                    freeTrialDays: nil
                ),
                PaywallPriceInput(
                    productID: RevenueCatConfig.lifetimeProductID,
                    displayPrice: "$199.00",
                    freeTrialDays: nil
                )
            ]
        )
        #expect(merged.map(\.productID) == [
            RevenueCatConfig.annualProductID,
            RevenueCatConfig.monthlyProductID
        ])
        #expect(merged[0].displayPrice == "$44.99")
        #expect(merged[0].freeTrialDays == 14)

        let plans = PaywallPlanPresentation.resolvedPlans(livePrices: merged)
        #expect(plans[0].priceLine == "$44.99/yr")
        #expect(plans[0].usesLivePrice)
        #expect(plans[0].trialLine == "14-day free trial")
        #expect(plans[0].disclosure.contains("$44.99/yr"))
        #expect(plans[1].priceLine == "€6.99/mo")
        #expect(plans[1].trialLine == nil)
        #expect(plans[1].usesLivePrice)
    }

    @Test func knownIneligibleIntroHidesTheTrialOnALivePlan() {
        let plans = PaywallPlanPresentation.resolvedPlans(
            livePrices: [
                PaywallPriceInput(
                    productID: RevenueCatConfig.annualProductID,
                    displayPrice: "$49.99",
                    freeTrialDays: 14
                )
            ],
            introEligibility: [RevenueCatConfig.annualProductID: false]
        )
        #expect(plans[0].trialLine == nil)
        #expect(plans[0].priceLine == "$49.99/yr")
        #expect(plans[0].disclosure == "$49.99/yr. Auto-renews until cancelled.")
        #expect(plans[1].usesLivePrice == false)
        #expect(plans[1].priceLine == "$5.99/mo")
        #expect(plans[1].trialLine == "14-day free trial")
    }

    @Test func lifetimeQuotesAreDroppedFromThePaywall() {
        let plans = PaywallPlanPresentation.resolvedPlans(livePrices: [
            PaywallPriceInput(
                productID: RevenueCatConfig.lifetimeProductID,
                displayPrice: "$99.99",
                freeTrialDays: nil
            ),
            PaywallPriceInput(
                productID: RevenueCatConfig.annualProductID,
                displayPrice: "Lifetime",
                freeTrialDays: nil
            )
        ])
        #expect(plans.allSatisfy { $0.productID != RevenueCatConfig.lifetimeProductID })
        #expect(plans[0].usesLivePrice == false)
        #expect(plans[0].priceLine == PaywallPlanPresentation.annualFallbackPrice)
        #expect(plans.allSatisfy { PaywallUpgradeCopy.mentionsLifetime($0.priceLine) == false })
        #expect(plans.allSatisfy { PaywallUpgradeCopy.mentionsLifetime($0.disclosure) == false })
        #expect(plans.allSatisfy { PaywallUpgradeCopy.mentionsLifetime($0.title) == false })
    }

    @Test func upgradeSurfacesDoNotMentionLifetime() {
        #expect(!PaywallUpgradeCopy.userFacingLines.isEmpty)
        for line in PaywallUpgradeCopy.userFacingLines {
            #expect(PaywallUpgradeCopy.mentionsLifetime(line) == false)
        }
    }
}

@Suite
struct PremiumUpgradeEntryTests {

    @Test func headerUpgradeShowsForFreeUsersAndHidesForPremium() {
        #expect(PremiumUpgradeEntry.showsPersistentUpgrade(isPremium: false))
        #expect(PremiumUpgradeEntry.showsPersistentUpgrade(isPremium: true) == false)
    }

    @Test func dismissedHomeCardLeavesTheHeaderUpgradeAvailable() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(
            PremiumPromptPolicy.shouldShowHomePremiumCard(
                isPremium: false,
                dismissed: true,
                snoozeUntil: nil,
                completedSessionCount: 4,
                now: now
            ) == false
        )
        #expect(PremiumUpgradeEntry.showsPersistentUpgrade(isPremium: false))
        #expect(PremiumUpgradeEntry.showsPersistentUpgrade(isPremium: true) == false)
    }
}

@Suite
struct PaywallSourceCatalogTests {

    @Test func everyUpgradeEntryHasADistinctSafeSource() {
        let sources = PaywallSource.allCases
        let rawValues = sources.map(\.rawValue)
        #expect(Set(rawValues).count == rawValues.count)
        let required: Set<PaywallSource> = [
            .homeHeader,
            .homeCard,
            .homeReadiness,
            .planHeader,
            .subscriptionSettings,
            .postWorkout,
            .aiChat,
            .coachUpgradeCard,
            .dailyAdjust,
            .dailyAdjustFreeWhy,
            .weeklyInsight,
            .readinessDetail,
            .dataExport,
            .programBuilder,
            .programTemplates,
            .aiProgramChat,
            .guidedCoachProgram,
            .guidedCoachMessage
        ]
        #expect(Set(sources) == required)
        for source in sources {
            #expect(AnalyticsPrivacy.safeToken(source.rawValue) == source.rawValue)
        }
        let props = PaywallAnalytics.properties(feature: .aiCoach, source: "ada@example.com", plan: .annual)
        #expect(props["source"] == nil)
        #expect(props["feature"] == "aiCoach")
        #expect(props["plan"] == "annual")
    }
}

@Suite
@MainActor
struct PaywallFunnelSourceTests {

    @Test func viewedTrialPurchaseFailureAndDismissCarrySource() {
        let harness = makePaywallHarness()
        defer { harness.destroy() }
        let source = PaywallSource.homeHeader.rawValue

        #expect(AnalyticsEvent.paywallViewed.rawValue == "paywall_viewed")
        #expect(AnalyticsEvent.trialStarted.rawValue == "trial_started")
        #expect(AnalyticsEvent.subscriptionPurchased.rawValue == "subscription_purchased")
        #expect(AnalyticsEvent.purchaseFailed.rawValue == "purchase_failed")
        #expect(AnalyticsEvent.paywallDismissed.rawValue == "paywall_dismissed")

        #expect(harness.service.trackPaywallViewed(
            feature: PremiumFeature.aiCoach.rawValue,
            source: source,
            presentationID: "home-header-1"
        ))
        #expect(harness.service.funnelSnapshot.lastPaywallSource == source)

        let trial = TrialStartDetector.makeObservation(
            productID: RevenueCatConfig.annualProductID,
            startedAt: Date(timeIntervalSince1970: 1_800_000_000),
            channel: .storeKit
        )
        #expect(harness.service.trackTrialStarted(trial, source: source))
        #expect(harness.sink.properties(for: .trialStarted).last?["source"] == source)
        #expect(harness.sink.properties(for: .trialStarted).last?["channel"] == TrialBillingChannel.storeKit.rawValue)

        harness.service.track(
            .subscriptionPurchased,
            properties: PaywallAnalytics.properties(feature: .aiCoach, source: source, plan: .annual)
        )
        let purchased = harness.sink.properties(for: .subscriptionPurchased).last
        #expect(purchased?["source"] == source)
        #expect(purchased?["plan"] == PaywallBillingPeriod.annual.rawValue)
        #expect(purchased?["feature"] == PremiumFeature.aiCoach.rawValue)

        harness.service.track(.purchaseCompleted, properties: [
            "source": PaywallSource.planHeader.rawValue,
            "plan": PaywallBillingPeriod.monthly.rawValue,
            "feature": PremiumFeature.readinessTrends.rawValue,
            "message": "ada@example.com"
        ])
        let completed = harness.sink.properties(for: .purchaseCompleted).last
        #expect(completed?["source"] == PaywallSource.planHeader.rawValue)
        #expect(completed?["plan"] == "monthly")
        #expect(completed?["message"] == nil)

        harness.service.track(.purchaseFailed, properties: [
            "code": PurchaseFailureCode.networkError.rawValue,
            "source": PaywallSource.subscriptionSettings.rawValue,
            "message": "Unable to reach the store for ada@example.com"
        ])
        let failed = harness.sink.properties(for: .purchaseFailed).last
        #expect(failed?["code"] == PurchaseFailureCode.networkError.rawValue)
        #expect(failed?["source"] == PaywallSource.subscriptionSettings.rawValue)
        #expect(failed?["message"] == nil)

        harness.service.track(
            .paywallDismissed,
            properties: PaywallAnalytics.properties(feature: nil, source: PaywallSource.dataExport.rawValue)
        )
        #expect(harness.sink.properties(for: .paywallDismissed).last?["source"] == PaywallSource.dataExport.rawValue)
        #expect(harness.sink.properties(for: .paywallDismissed).last?["feature"] == "unknown")

        let leaked = harness.sink.events
            .flatMap { $0.properties.values }
            .joined(separator: " ")
        #expect(leaked.contains("ada@example.com") == false)
        #expect(leaked.contains(RevenueCatConfig.lifetimeProductID) == false)
    }

    private struct Harness {
        var suiteName: String
        var defaults: UserDefaults
        var sink: PaywallRecordingSink
        var service: AnalyticsService

        func destroy() {
            defaults.removePersistentDomain(forName: suiteName)
        }
    }

    private func makePaywallHarness() -> Harness {
        let suiteName = "fitlog.tests.paywall.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let store = FunnelAnalyticsStore(defaults: defaults)
        let sink = PaywallRecordingSink()
        let service = AnalyticsService(sink: sink, store: store, now: { Date(timeIntervalSince1970: 1_800_000_000) })
        return Harness(suiteName: suiteName, defaults: defaults, sink: sink, service: service)
    }
}

@MainActor
private final class PaywallRecordingSink: AnalyticsSink {
    private(set) var events: [(event: AnalyticsEvent, properties: [String: String])] = []

    func track(_ event: AnalyticsEvent, properties: [String: String]) {
        events.append((event, properties))
    }

    func properties(for event: AnalyticsEvent) -> [[String: String]] {
        events.filter { $0.event == event }.map(\.properties)
    }
}

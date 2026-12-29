//
//  PaywallFunnelEventsTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
@MainActor
struct PaywallFunnelEventsTests {

    @Test func productsLoadedResult_classifiesBothPartialNoneAndError() {
        let monthly = RevenueCatConfig.monthlyProductID
        let annual = RevenueCatConfig.annualProductID
        #expect(PaywallProductsLoadResult.classify(
            loadedProductIDs: [monthly, annual],
            loadFailed: false
        ) == .both)
        #expect(PaywallProductsLoadResult.classify(
            loadedProductIDs: [annual],
            loadFailed: false
        ) == .partial)
        #expect(PaywallProductsLoadResult.classify(
            loadedProductIDs: [],
            loadFailed: false
        ) == .none)
        #expect(PaywallProductsLoadResult.classify(
            loadedProductIDs: [monthly, annual],
            loadFailed: true
        ) == .error)
        #expect(PaywallProductsLoadResult.shouldIgnoreInterruptedLoad(CancellationError()))
        #expect(!PaywallProductsLoadResult.shouldIgnoreInterruptedLoad(URLError(.notConnectedToInternet)))
    }

    @Test func unfinishedDismiss_doesNotReuseTheNoneToken() {
        let props = PaywallFunnelEvents.dismissProperties(
            base: [:],
            productsLoaded: nil,
            ctaEnabled: false
        )
        #expect(props["products_loaded"] == nil)
        #expect(props["cta_enabled"] == "false")
    }

    @Test func eachPaywallPoint_emitsCategoricalEvents() {
        let harness = makeHarness()
        defer { harness.destroy() }
        let analytics = harness.service

        PaywallFunnelEvents.trackProductsLoaded(.partial, analytics: analytics)
        PaywallFunnelEvents.trackCTAState(
            enabled: false,
            plan: .annual,
            trialShown: true,
            analytics: analytics
        )
        PaywallFunnelEvents.trackPlanSelected(
            plan: .monthly,
            source: PaywallSource.homeHeader.rawValue,
            analytics: analytics
        )
        PaywallFunnelEvents.trackRetryTapped(analytics: analytics)
        PaywallFunnelEvents.trackPurchasePending(
            source: PaywallSource.homeCard.rawValue,
            plan: .annual,
            analytics: analytics
        )
        analytics.track(
            .paywallDismissed,
            properties: PaywallFunnelEvents.dismissProperties(
                base: PaywallAnalytics.properties(
                    feature: .aiCoach,
                    source: PaywallSource.homeHeader.rawValue,
                    plan: .annual
                ),
                productsLoaded: .partial,
                ctaEnabled: false
            )
        )

        #expect(harness.sink.events.map(\.event) == [
            .paywallProductsLoaded,
            .paywallPurchaseCTAState,
            .paywallPlanSelected,
            .paywallRetryTapped,
            .purchasePending,
            .paywallDismissed
        ])
        #expect(harness.sink.properties(for: .paywallProductsLoaded).last == ["result": "partial"])
        #expect(harness.sink.properties(for: .paywallPurchaseCTAState).last == [
            "enabled": "false",
            "plan": "annual",
            "trial_shown": "true"
        ])
        #expect(harness.sink.properties(for: .paywallPlanSelected).last?["plan"] == "monthly")
        #expect(harness.sink.properties(for: .paywallPlanSelected).last?["source"] == "home_header")
        #expect(harness.sink.properties(for: .paywallRetryTapped).last == [:])
        #expect(harness.sink.properties(for: .purchasePending).last?["plan"] == "annual")
        let dismissed = harness.sink.properties(for: .paywallDismissed).last
        #expect(dismissed?["products_loaded"] == "partial")
        #expect(dismissed?["cta_enabled"] == "false")
        #expect(dismissed?["source"] == "home_header")
    }

    @Test func dismissProperties_omitProductsLoadedWhenTheLoadHasNotFinished() {
        let unfinished = PaywallFunnelEvents.dismissProperties(
            base: ["source": "home_header"],
            productsLoaded: nil,
            ctaEnabled: false
        )
        #expect(unfinished["products_loaded"] == nil)
        #expect(unfinished["cta_enabled"] == "false")

        let empty = PaywallFunnelEvents.dismissProperties(
            base: [:],
            productsLoaded: PaywallProductsLoadResult.none,
            ctaEnabled: true
        )
        #expect(empty["products_loaded"] == "none")
    }

    @Test func privacy_dropsIdentifiersAndUnknownTokens() {
        let loaded = AnalyticsPrivacy.sanitize(
            event: .paywallProductsLoaded,
            properties: ["result": "both", "receipt": "abc", "idfv": UUID().uuidString]
        )
        #expect(loaded == ["result": "both"])

        let selected = AnalyticsPrivacy.sanitize(
            event: .paywallPlanSelected,
            properties: [
                "plan": "annual",
                "source": "ada@example.com",
                "appUserID": "$RCAnonymousID:xyz"
            ]
        )
        #expect(selected["plan"] == "annual")
        #expect(selected["source"] == nil)
        #expect(selected["appUserID"] == nil)

        let dismissed = AnalyticsPrivacy.sanitize(
            event: .paywallDismissed,
            properties: [
                "feature": "aiCoach",
                "source": "home_header",
                "plan": "annual",
                "products_loaded": "none",
                "cta_enabled": "true",
                "install": "secret"
            ]
        )
        #expect(dismissed["products_loaded"] == "none")
        #expect(dismissed["cta_enabled"] == "true")
        #expect(dismissed["install"] == nil)
    }

    @Test func analyticsService_recordsDailyCountsForAllowlistedPaywallEvents() {
        let harness = makeHarness()
        defer { harness.destroy() }
        harness.service.track(.paywallShown, properties: ["source": "home_header"])
        harness.service.track(.paywallProductsLoaded, properties: ["result": "both"])
        harness.service.track(.purchaseFailed, properties: ["code": "network_error"])
        harness.service.track(.paywallViewed, properties: ["source": "home_header"])

        let today = FunnelDailyAggregator.utcDayString(for: harness.now)
        let counts = harness.daily.aggregator.counts(for: today)
        #expect(counts["paywall_shown"] == 1)
        #expect(counts["paywall_products_loaded:both"] == 1)
        #expect(counts["purchase_failed"] == 1)
        #expect(counts["paywall_viewed"] == nil)
    }

    @Test func trialStarted_dailyCountFollowsFunnelDedupe() {
        let harness = makeHarness()
        defer { harness.destroy() }
        let started = harness.now
        let storeKit = TrialStartDetector.makeObservation(
            productID: RevenueCatConfig.monthlyProductID,
            startedAt: started,
            channel: .storeKit
        )
        let revenueCat = TrialStartDetector.makeObservation(
            productID: RevenueCatConfig.monthlyProductID,
            startedAt: started,
            channel: .revenueCat
        )
        #expect(harness.service.trackTrialStarted(storeKit))
        #expect(!harness.service.trackTrialStarted(revenueCat))
        let today = FunnelDailyAggregator.utcDayString(for: harness.now)
        #expect(harness.daily.aggregator.counts(for: today)["trial_started"] == 1)
        #expect(harness.service.funnelSnapshot.trialStartedCount == 1)
    }

    private struct Harness {
        var suiteName: String
        var defaults: UserDefaults
        var sink: RecordingSink
        var service: AnalyticsService
        var daily: FunnelDailyCountStore
        var now: Date

        func destroy() {
            defaults.removePersistentDomain(forName: suiteName)
        }
    }

    private final class RecordingSink: AnalyticsSink {
        private(set) var events: [(event: AnalyticsEvent, properties: [String: String])] = []

        func track(_ event: AnalyticsEvent, properties: [String: String]) {
            events.append((event, properties))
        }

        func properties(for event: AnalyticsEvent) -> [[String: String]] {
            events.filter { $0.event == event }.map(\.properties)
        }
    }

    private func makeHarness() -> Harness {
        let suiteName = "fitlog.tests.paywall.funnel.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let now = Date(timeIntervalSince1970: 1_798_675_200) // 2026-12-29 00:00:00 UTC
        let sink = RecordingSink()
        let daily = FunnelDailyCountStore(defaults: defaults)
        let service = AnalyticsService(
            sink: sink,
            store: FunnelAnalyticsStore(defaults: defaults),
            dailyCountStore: daily,
            now: { now }
        )
        return Harness(
            suiteName: suiteName,
            defaults: defaults,
            sink: sink,
            service: service,
            daily: daily,
            now: now
        )
    }
}

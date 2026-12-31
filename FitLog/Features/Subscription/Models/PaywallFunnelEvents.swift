//
//  PaywallFunnelEvents.swift
//  FitLog
//
//  Categorical paywall instrumentation. Tokens pass AnalyticsPrivacy.
//

import Foundation

enum PaywallProductsLoadResult: String, Sendable, Equatable {
    case both
    case partial
    case none
    case error

    static func classify(
        loadedProductIDs: [String],
        expectedProductIDs: [String] = SubscriptionCatalog.autoRenewableProductIDs,
        loadFailed: Bool
    ) -> PaywallProductsLoadResult {
        if loadFailed { return .error }
        let loaded = Set(loadedProductIDs)
        let expected = Set(expectedProductIDs)
        let matched = loaded.intersection(expected)
        if matched.isEmpty { return .none }
        if matched == expected { return .both }
        return .partial
    }

    static func shouldIgnoreInterruptedLoad(_ error: Error) -> Bool {
        error is CancellationError
    }
}

enum PaywallFunnelEvents {
    @MainActor
    static func trackProductsLoaded(
        _ result: PaywallProductsLoadResult,
        analytics: AnalyticsService = .shared
    ) {
        analytics.track(.paywallProductsLoaded, properties: ["result": result.rawValue])
    }

    @MainActor
    static func trackCTAState(
        enabled: Bool,
        plan: PaywallBillingPeriod?,
        trialShown: Bool,
        analytics: AnalyticsService = .shared
    ) {
        var properties = [
            "enabled": enabled ? "true" : "false",
            "trial_shown": trialShown ? "true" : "false"
        ]
        if let plan {
            properties["plan"] = plan.rawValue
        }
        analytics.track(.paywallPurchaseCTAState, properties: properties)
    }

    @MainActor
    static func trackPlanSelected(
        plan: PaywallBillingPeriod,
        source: String?,
        analytics: AnalyticsService = .shared
    ) {
        var properties = ["plan": plan.rawValue]
        if let source, let token = AnalyticsPrivacy.safeToken(source) {
            properties["source"] = token
        }
        analytics.track(.paywallPlanSelected, properties: properties)
    }

    @MainActor
    static func trackRetryTapped(analytics: AnalyticsService = .shared) {
        analytics.track(.paywallRetryTapped)
    }

    @MainActor
    static func trackPurchasePending(
        source: String?,
        plan: PaywallBillingPeriod?,
        analytics: AnalyticsService = .shared
    ) {
        var properties: [String: String] = [:]
        if let source, let token = AnalyticsPrivacy.safeToken(source) {
            properties["source"] = token
        }
        if let plan {
            properties["plan"] = plan.rawValue
        }
        analytics.track(.purchasePending, properties: properties)
    }

    static func dismissProperties(
        base: [String: String],
        productsLoaded: PaywallProductsLoadResult?,
        ctaEnabled: Bool
    ) -> [String: String] {
        var properties = base
        if let productsLoaded {
            properties["products_loaded"] = productsLoaded.rawValue
        }
        properties["cta_enabled"] = ctaEnabled ? "true" : "false"
        return properties
    }
}

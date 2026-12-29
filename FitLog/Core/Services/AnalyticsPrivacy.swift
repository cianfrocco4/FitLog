//
//  AnalyticsPrivacy.swift
//  FitLog
//
//  Allow-list for analytics properties. Applied before any sink so OSLog and
//  the on-device funnel store never receive raw readiness scores or localized
//  purchase-error strings.
//

import Foundation
import StoreKit

#if canImport(RevenueCat)
import RevenueCat
#endif

/// Coarse purchase-failure token. Localized StoreKit / RevenueCat text is never stored.
enum PurchaseFailureCode: String, Sendable, Equatable {
    case userCancelled = "user_cancelled"
    case networkError = "network_error"
    case storeProblem = "store_problem"
    case notAllowed = "not_allowed"
    case entitlementNotActive = "entitlement_not_active"
    case notConfigured = "not_configured"
    case unknown = "unknown"

    static func classify(_ error: Error) -> PurchaseFailureCode {
        classify(error, depth: 0)
    }

    /// Maps an already-built message. Known codes pass through. Any other text
    /// becomes a coarse code — the original string is discarded.
    static func classify(message: String) -> PurchaseFailureCode {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if let known = PurchaseFailureCode(rawValue: trimmed) {
            return known
        }
        let lower = trimmed.lowercased()
        if lower.contains("cancel") { return .userCancelled }
        if lower.contains("not allowed") || lower.contains("not permitted") || lower.contains("restricted") {
            return .notAllowed
        }
        if lower.contains("network") || lower.contains("internet") || lower.contains("offline")
            || lower.contains("timed out") || lower.contains("timeout") || lower.contains("connect") {
            return .networkError
        }
        if lower.contains("not configured") { return .notConfigured }
        if lower.contains("app store") || lower.contains("store") || lower.contains("unavailable") {
            return .storeProblem
        }
        return .unknown
    }

    private static func classify(_ error: Error, depth: Int) -> PurchaseFailureCode {
        let direct = classifyDirect(error)
        if direct != .unknown { return direct }
        if depth > 0 { return .unknown }
        let nsError = error as NSError
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? Error {
            let nested = classify(underlying, depth: 1)
            if nested != .unknown { return nested }
        }
        return classify(message: nsError.localizedDescription)
    }

    private static func classifyDirect(_ error: Error) -> PurchaseFailureCode {
        if let service = error as? PurchaseServiceError {
            switch service {
            case .purchaseCancelled:
                return .userCancelled
            case .notConfigured:
                return .notConfigured
            case .noPackageSelected:
                return .storeProblem
            case .underlying(let message):
                return classify(message: message)
            }
        }
        if let storeKit = error as? StoreKitError {
            switch storeKit {
            case .userCancelled:
                return .userCancelled
            case .networkError:
                return .networkError
            case .unknown:
                return .unknown
            default:
                return .storeProblem
            }
        }
        if let purchase = error as? Product.PurchaseError {
            switch purchase {
            case .purchaseNotAllowed:
                return .notAllowed
            default:
                return .storeProblem
            }
        }
#if canImport(RevenueCat)
        if let code = error as? ErrorCode {
            switch code {
            case .purchaseCancelledError:
                return .userCancelled
            case .networkError:
                return .networkError
            case .purchaseNotAllowedError:
                return .notAllowed
            case .storeProblemError, .productNotAvailableForPurchaseError, .purchaseInvalidError:
                return .storeProblem
            default:
                return .unknown
            }
        }
#endif
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            return .networkError
        }
        if nsError.domain == SKErrorDomain, let code = SKError.Code(rawValue: nsError.code) {
            switch code {
            case .paymentCancelled, .overlayCancelled:
                return .userCancelled
            case .paymentNotAllowed, .clientInvalid, .privacyAcknowledgementRequired,
                 .cloudServicePermissionDenied, .unauthorizedRequestData:
                return .notAllowed
            case .cloudServiceNetworkConnectionFailed:
                return .networkError
            case .unknown:
                return .unknown
            default:
                return .storeProblem
            }
        }
        return .unknown
    }
}

enum ShareAnalyticsToken {
    static func variant(_ value: String) -> String? {
        switch value {
        case "summary", "pr", "milestone": return value
        default: return nil
        }
    }

    static func format(_ value: String) -> String? {
        switch value {
        case "story_9x16", "post_4x5", "square_1x1": return value
        default: return nil
        }
    }

    static func channel(_ value: String) -> String? {
        switch value {
        case "image", "text": return value
        default: return nil
        }
    }
}

enum AnalyticsPrivacy {
    /// Properties safe to hand to a sink.
    ///
    /// Funnel events keep their categorical allow-list. `readiness_viewed` is
    /// reduced to a band. `purchase_failed` keeps a coarse code and an optional
    /// paywall source. Purchase success keeps feature, source, and plan.
    /// Other events are unchanged.
    static func sanitize(event: AnalyticsEvent, properties: [String: String]) -> [String: String] {
        switch event {
        case .readinessViewed:
            return readinessProperties(properties)
        case .purchaseFailed:
            return purchaseFailureProperties(properties)
        case .subscriptionPurchased, .purchaseCompleted:
            return subscriptionPurchaseProperties(properties)
        case .paywallProductsLoaded:
            return productsLoadedProperties(properties)
        case .paywallPurchaseCTAState:
            return ctaStateProperties(properties)
        case .paywallPlanSelected:
            return planSelectedProperties(properties)
        case .paywallRetryTapped:
            return [:]
        case .purchasePending:
            return purchasePendingProperties(properties)
        case .paywallDismissed:
            return paywallDismissedProperties(properties)
        case .paywallShown:
            return paywallShownProperties(properties)
        default:
            break
        }
        guard let step = FunnelStep(event: event) else { return properties }
        var cleaned: [String: String] = [:]
        for (key, value) in properties {
            guard let safe = sanitizedValue(key: key, value: value, step: step) else { continue }
            cleaned[key] = safe
        }
        return cleaned
    }

    static func purchaseFailureProperties(for error: Error) -> [String: String] {
        ["code": PurchaseFailureCode.classify(error).rawValue]
    }

    /// `low` / `moderate` / `good` / `optimal`, matching `ReadinessBand`. Anything
    /// that is not a band name or a whole-number score becomes `unknown`.
    static func readinessBand(from raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowered = trimmed.lowercased()
        if let band = ReadinessBand(rawValue: lowered) {
            return band.rawValue
        }
        if let score = Int(trimmed) {
            return ReadinessScoreCalculator.band(for: score).rawValue
        }
        return "unknown"
    }

    private static func readinessProperties(_ properties: [String: String]) -> [String: String] {
        let raw = properties["band"] ?? properties["score"] ?? ""
        return ["band": readinessBand(from: raw)]
    }

    private static func purchaseFailureProperties(_ properties: [String: String]) -> [String: String] {
        let raw = properties["code"] ?? properties["message"] ?? ""
        var cleaned: [String: String] = ["code": PurchaseFailureCode.classify(message: raw).rawValue]
        if let source = properties["source"], let token = safeToken(source) {
            cleaned["source"] = token
        }
        return cleaned
    }

    private static func productsLoadedProperties(_ properties: [String: String]) -> [String: String] {
        guard let result = properties["result"],
              PaywallProductsLoadResult(rawValue: result) != nil
        else { return [:] }
        return ["result": result]
    }

    private static func ctaStateProperties(_ properties: [String: String]) -> [String: String] {
        var cleaned: [String: String] = [:]
        if let enabled = properties["enabled"], enabled == "true" || enabled == "false" {
            cleaned["enabled"] = enabled
        }
        if let plan = properties["plan"],
           plan == PaywallBillingPeriod.monthly.rawValue || plan == PaywallBillingPeriod.annual.rawValue {
            cleaned["plan"] = plan
        }
        if let trial = properties["trial_shown"], trial == "true" || trial == "false" {
            cleaned["trial_shown"] = trial
        }
        return cleaned
    }

    private static func planSelectedProperties(_ properties: [String: String]) -> [String: String] {
        var cleaned: [String: String] = [:]
        if let plan = properties["plan"],
           plan == PaywallBillingPeriod.monthly.rawValue || plan == PaywallBillingPeriod.annual.rawValue {
            cleaned["plan"] = plan
        }
        if let source = properties["source"], let token = safeToken(source) {
            cleaned["source"] = token
        }
        return cleaned
    }

    private static func purchasePendingProperties(_ properties: [String: String]) -> [String: String] {
        var cleaned: [String: String] = [:]
        if let source = properties["source"], let token = safeToken(source) {
            cleaned["source"] = token
        }
        if let plan = properties["plan"],
           plan == PaywallBillingPeriod.monthly.rawValue || plan == PaywallBillingPeriod.annual.rawValue {
            cleaned["plan"] = plan
        }
        return cleaned
    }

    private static func paywallShownProperties(_ properties: [String: String]) -> [String: String] {
        paywallContextProperties(properties)
    }

    private static func paywallDismissedProperties(_ properties: [String: String]) -> [String: String] {
        var cleaned = paywallContextProperties(properties)
        if let loaded = properties["products_loaded"],
           loaded == "unfinished" || PaywallProductsLoadResult(rawValue: loaded) != nil {
            cleaned["products_loaded"] = loaded
        }
        if let enabled = properties["cta_enabled"], enabled == "true" || enabled == "false" {
            cleaned["cta_enabled"] = enabled
        }
        return cleaned
    }

    private static func paywallContextProperties(_ properties: [String: String]) -> [String: String] {
        var cleaned: [String: String] = [:]
        if let feature = properties["feature"],
           (feature == "unknown" || PremiumFeature(rawValue: feature) != nil) {
            cleaned["feature"] = feature
        }
        if let source = properties["source"], let token = safeToken(source) {
            cleaned["source"] = token
        }
        if let plan = properties["plan"],
           plan == PaywallBillingPeriod.monthly.rawValue || plan == PaywallBillingPeriod.annual.rawValue {
            cleaned["plan"] = plan
        }
        return cleaned
    }

    /// Purchase success keeps a feature token, paywall source, and monthly/annual plan.
    private static func subscriptionPurchaseProperties(_ properties: [String: String]) -> [String: String] {
        var cleaned: [String: String] = [:]
        if let feature = properties["feature"],
           (feature == "unknown" || PremiumFeature(rawValue: feature) != nil) {
            cleaned["feature"] = feature
        }
        if let source = properties["source"], let token = safeToken(source) {
            cleaned["source"] = token
        }
        if let plan = properties["plan"], plan == PaywallBillingPeriod.monthly.rawValue || plan == PaywallBillingPeriod.annual.rawValue {
            cleaned["plan"] = plan
        }
        return cleaned
    }

    static func containsDisallowedContent(_ text: String) -> Bool {
        let lower = text.lowercased()
        let needles = [
            "@",
            "rcanonymous",
            "appleid",
            "idfa",
            "idfv",
            "user_id",
            "userid",
            "app_user",
            "appuser",
            "transaction",
            "receipt",
            "bearer"
        ]
        return needles.contains { lower.contains($0) }
    }

    private static func sanitizedValue(key: String, value: String, step: FunnelStep) -> String? {
        switch (step, key) {
        case (.onboardingStepCompleted, "step"):
            return safeToken(value)
        case (.onboardingCompleted, "path"):
            return OnboardingCompletionPath(rawValue: value)?.rawValue
        case (.onboardingCompleted, "duration_bucket"):
            return OnboardingDurationBucket(rawValue: value)?.rawValue
        case (.paywallViewed, "feature"):
            if value == "unknown" { return value }
            return PremiumFeature(rawValue: value)?.rawValue
        case (.paywallViewed, "source"):
            return safeToken(value)
        case (.trialStarted, "channel"):
            return TrialBillingChannel(rawValue: value)?.rawValue
        case (.trialStarted, "source"):
            return safeToken(value)
        case (.trialRecapShown, "will_renew"):
            if value == "true" || value == "false" { return value }
            return nil
        case (.trialRecapAction, "action"):
            return TrialRecapAnalyticsAction(rawValue: value)?.rawValue ?? safeToken(value)
        case (.reviewPromptShown, "surface"), (.reviewPromptShown, "reason"):
            return safeToken(value)
        case (.sharePreviewOpened, "variant"), (.shareCompleted, "variant"):
            return ShareAnalyticsToken.variant(value)
        case (.sharePreviewOpened, "format"), (.shareCompleted, "format"):
            return ShareAnalyticsToken.format(value)
        case (.sharePreviewOpened, "channel"), (.shareCompleted, "channel"):
            return ShareAnalyticsToken.channel(value)
        default:
            return nil
        }
    }

    /// Short categorical token. Rejects emails, ids, and free-form text.
    static func safeToken(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...48).contains(trimmed.count) else { return nil }
        guard trimmed.range(of: #"^[A-Za-z0-9_\.\-]+$"#, options: .regularExpression) != nil else { return nil }
        if trimmed.range(
            of: #"^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$"#,
            options: .regularExpression
        ) != nil {
            return nil
        }
        if containsDisallowedContent(trimmed) { return nil }
        return trimmed
    }
}

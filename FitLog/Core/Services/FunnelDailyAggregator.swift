//
//  FunnelDailyAggregator.swift
//  FitLog
//
//  Pure daily paywall-funnel counters. Keys are allowlisted event names plus
//  optional categorical values. No identifiers, timestamps, or free-form text.
//

import Foundation

/// Allowlisted count keys uploaded as anonymous daily totals.
enum FunnelDailyCountKey {
    static let paywallShown = "paywall_shown"
    static let purchaseStarted = "purchase_started"
    static let purchasePending = "purchase_pending"
    static let purchaseFailed = "purchase_failed"
    static let purchaseCancelled = "purchase_cancelled"
    static let trialStarted = "trial_started"

    static let productsLoadedResults: Set<String> = ["both", "partial", "none", "error"]
    static let planValues: Set<String> = ["monthly", "annual"]
    static let ctaEnabledValues: Set<String> = ["true", "false"]

    static let bareEvents: Set<String> = [
        paywallShown,
        purchaseStarted,
        purchasePending,
        purchaseFailed,
        purchaseCancelled,
        trialStarted
    ]

    /// Builds `event` or `event:value` when the pair is allowlisted.
    static func make(event: String, value: String?) -> String? {
        if bareEvents.contains(event) {
            guard value == nil || value?.isEmpty == true else { return nil }
            return event
        }
        guard let value, !value.isEmpty else { return nil }
        switch event {
        case "paywall_products_loaded":
            return productsLoadedResults.contains(value) ? "\(event):\(value)" : nil
        case "paywall_plan_selected":
            return planValues.contains(value) ? "\(event):\(value)" : nil
        case "paywall_purchase_cta_state":
            return ctaEnabledValues.contains(value) ? "\(event):\(value)" : nil
        default:
            return nil
        }
    }

    static func isAllowed(_ key: String) -> Bool {
        if bareEvents.contains(key) { return true }
        let parts = key.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else { return false }
        return make(event: String(parts[0]), value: String(parts[1])) == key
    }

    static var allAllowed: Set<String> {
        var keys = bareEvents
        for result in productsLoadedResults {
            keys.insert("paywall_products_loaded:\(result)")
        }
        for plan in planValues {
            keys.insert("paywall_plan_selected:\(plan)")
        }
        for enabled in ctaEnabledValues {
            keys.insert("paywall_purchase_cta_state:\(enabled)")
        }
        return keys
    }
}

/// In-memory daily buckets. Persistence lives in `FunnelDailyCountStore`.
struct FunnelDailyAggregator: Equatable, Sendable {
    static let maxCountPerKey = 10_000
    static let maxRetainedDays = 14

    /// UTC `YYYY-MM-DD` → allowlisted key → count.
    private(set) var days: [String: [String: Int]]

    init(days: [String: [String: Int]] = [:]) {
        self.days = days
    }

    static func utcDayString(for date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let year = parts.year ?? 1970
        let month = parts.month ?? 1
        let day = parts.day ?? 1
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    /// Maps a sanitized analytics event onto an allowlisted count key.
    static func countKey(event: AnalyticsEvent, properties: [String: String]) -> String? {
        switch event {
        case .paywallShown:
            return FunnelDailyCountKey.make(event: event.rawValue, value: nil)
        case .paywallProductsLoaded:
            return FunnelDailyCountKey.make(event: event.rawValue, value: properties["result"])
        case .paywallPlanSelected:
            return FunnelDailyCountKey.make(event: event.rawValue, value: properties["plan"])
        case .paywallPurchaseCTAState:
            return FunnelDailyCountKey.make(event: event.rawValue, value: properties["enabled"])
        case .purchaseStarted:
            return FunnelDailyCountKey.make(event: event.rawValue, value: nil)
        case .purchasePending:
            return FunnelDailyCountKey.make(event: event.rawValue, value: nil)
        case .purchaseFailed:
            return FunnelDailyCountKey.make(event: event.rawValue, value: nil)
        case .purchaseCancelled:
            return FunnelDailyCountKey.make(event: event.rawValue, value: nil)
        case .trialStarted:
            return FunnelDailyCountKey.make(event: event.rawValue, value: nil)
        case .paywallDismissed, .paywallViewed, .purchaseCompleted, .subscriptionPurchased,
             .paywallRetryTapped, .aiBlockedByPaywall, .readinessViewed, .readinessAuthorized,
             .firstWorkoutLogged, .premiumCompAccessRefreshed, .restoreCompleted, .restoreFailed,
             .manageSubscriptionOpened, .onDeviceAIUsed, .onDeviceAIUnavailable,
             .aiRoutedCloudFallback, .onboardingStarted, .onboardingStepCompleted,
             .onboardingCompleted, .workoutLogged, .trialRecapShown, .trialRecapAction,
             .trialConvertedToPaid, .reviewPromptShown, .sharePreviewOpened, .shareCompleted:
            return nil
        }
    }

    @discardableResult
    mutating func record(event: AnalyticsEvent, properties: [String: String], now: Date) -> Bool {
        guard let key = Self.countKey(event: event, properties: properties) else { return false }
        return increment(key: key, now: now)
    }

    @discardableResult
    mutating func increment(key: String, now: Date) -> Bool {
        guard FunnelDailyCountKey.isAllowed(key) else { return false }
        let day = Self.utcDayString(for: now)
        var bucket = days[day] ?? [:]
        let next = min(Self.maxCountPerKey, (bucket[key] ?? 0) + 1)
        bucket[key] = next
        days[day] = bucket
        trim(keepingThrough: day)
        return true
    }

    func counts(for day: String) -> [String: Int] {
        days[day] ?? [:]
    }

    /// Completed UTC days only — never includes `now`'s calendar day.
    func completedDays(now: Date) -> [String] {
        let today = Self.utcDayString(for: now)
        return days.keys.filter { $0 < today && !(days[$0] ?? [:]).isEmpty }.sorted()
    }

    mutating func remove(day: String) {
        days.removeValue(forKey: day)
    }

    mutating func removeAll() {
        days.removeAll()
    }

    private mutating func trim(keepingThrough today: String) {
        let sorted = days.keys.sorted()
        guard sorted.count > Self.maxRetainedDays else { return }
        let overflow = sorted.count - Self.maxRetainedDays
        for day in sorted.prefix(overflow) where day != today {
            days.removeValue(forKey: day)
        }
    }
}

/// Upload body. Encoded JSON contains only `day`, `app_version`, and `counts`.
struct FunnelCountsUploadPayload: Equatable, Sendable {
    var day: String
    var appVersion: String
    var counts: [String: Int]

    static let allowedTopLevelKeys: Set<String> = ["day", "app_version", "counts"]

    func clampedCounts() -> [String: Int] {
        var cleaned: [String: Int] = [:]
        for (key, value) in counts {
            guard FunnelDailyCountKey.isAllowed(key) else { continue }
            cleaned[key] = min(FunnelDailyAggregator.maxCountPerKey, max(0, value))
        }
        return cleaned
    }

    func jsonObject() -> [String: Any] {
        [
            "day": day,
            "app_version": appVersion,
            "counts": clampedCounts()
        ]
    }

    func jsonData() throws -> Data {
        try JSONSerialization.data(withJSONObject: jsonObject(), options: [.sortedKeys])
    }

    func jsonText() throws -> String {
        let data = try jsonData()
        return String(data: data, encoding: .utf8) ?? ""
    }
}

enum FunnelCountsAppVersion {
    /// Coarse marketing version (`1.7`), never a build number or device token.
    static func coarse(from raw: String?) -> String {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let token = trimmed.split(separator: " ").first.map(String.init) ?? trimmed
        let parts = token.split(separator: ".")
        guard parts.count >= 2,
              parts[0].allSatisfy(\.isNumber),
              parts[1].allSatisfy(\.isNumber)
        else {
            return "1.7"
        }
        return "\(parts[0]).\(parts[1])"
    }

    static func current(bundle: Bundle = .main) -> String {
        coarse(from: bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
    }
}

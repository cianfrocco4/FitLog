//
//  TrialStartDetector.swift
//  FitLog
//
//  Decides when a free trial has started, without reading user ids.
//  StoreKit and RevenueCat share one dedupe key: catalog product + UTC day.
//

import Foundation

enum TrialBillingChannel: String, Sendable, Equatable {
    case revenueCat = "revenuecat"
    case storeKit = "storekit"
}

struct TrialStartObservation: Equatable, Sendable {
    var dedupeKey: String
    var channel: TrialBillingChannel
    var startedAt: Date
}

enum TrialStartDetector {
    static func makeObservation(
        productID: String,
        startedAt: Date,
        channel: TrialBillingChannel
    ) -> TrialStartObservation {
        TrialStartObservation(
            dedupeKey: dedupeKey(productID: productID, startedAt: startedAt),
            channel: channel,
            startedAt: startedAt
        )
    }

    /// Active RevenueCat trial only. Paid intro, promotional grants, and inactive
    /// entitlements are not trial starts.
    static func revenueCatObservation(
        isActive: Bool,
        isTrialPeriod: Bool,
        isPromotional: Bool,
        productID: String,
        startedAt: Date
    ) -> TrialStartObservation? {
        guard isActive, isTrialPeriod, !isPromotional else { return nil }
        let trimmed = productID.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased().hasPrefix("rc_promo") { return nil }
        return makeObservation(productID: trimmed, startedAt: startedAt, channel: .revenueCat)
    }

    static func dedupeKey(productID: String, startedAt: Date) -> String {
        "trial|\(productToken(productID))|\(utcDayStamp(startedAt))"
    }

    /// Known App Store product ids only. Anything else collapses to `subscription`
    /// so an unexpected identifier cannot be written into the local store.
    static func productToken(_ productID: String) -> String {
        let trimmed = productID.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowed = SubscriptionCatalog.autoRenewableProductIDs + [RevenueCatConfig.lifetimeProductID]
        if allowed.contains(trimmed) { return trimmed }
        return "subscription"
    }

    private static var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? TimeZone(identifier: "GMT")!
        return calendar
    }

    private static func utcDayStamp(_ date: Date) -> String {
        let parts = utcCalendar.dateComponents([.year, .month, .day], from: date)
        let year = parts.year ?? 0
        let month = parts.month ?? 0
        let day = parts.day ?? 0
        return String(format: "%04d-%02d-%02d", year, month, day)
    }
}

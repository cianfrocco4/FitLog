//
//  TrialConversionDetector.swift
//  FitLog
//
//  Detects a free-trial → paid renewal without reading user ids.
//  Conversion is `.trial` → `.normal` on an active, non-promotional entitlement.
//

import Foundation

enum EntitlementPeriodKind: String, Sendable, Equatable {
    case trial
    case intro
    case normal
    case unknown
}

struct TrialConversionObservation: Equatable, Sendable {
    var dedupeKey: String
    var convertedAt: Date
}

enum TrialConversionDetector {
    static func periodKind(isTrial: Bool, isIntro: Bool, isNormal: Bool) -> EntitlementPeriodKind {
        if isTrial { return .trial }
        if isIntro { return .intro }
        if isNormal { return .normal }
        return .unknown
    }

    /// Paid renewal after a previously observed trial. Intro pricing, promo grants,
    /// inactive entitlements, and a still-running trial are not conversions.
    static func observation(
        previousWasTrial: Bool,
        previousProductID: String?,
        isActive: Bool,
        periodKind: EntitlementPeriodKind,
        isPromotional: Bool,
        productID: String,
        convertedAt: Date
    ) -> TrialConversionObservation? {
        guard previousWasTrial else { return nil }
        guard isActive, !isPromotional else { return nil }
        guard periodKind == .normal else { return nil }
        let trimmed = productID.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased().hasPrefix("rc_promo") { return nil }
        let token = TrialStartDetector.productToken(trimmed.isEmpty ? (previousProductID ?? "") : trimmed)
        return TrialConversionObservation(
            dedupeKey: dedupeKey(productToken: token, convertedAt: convertedAt),
            convertedAt: convertedAt
        )
    }

    static func dedupeKey(productToken: String, convertedAt: Date) -> String {
        "trial_convert|\(productToken)|\(utcDayStamp(convertedAt))"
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

//
//  TrialRecapDedupeKey.swift
//  FitLog
//
//  Privacy-safe recap keys: catalog product token + trial expiration stamp.
//

import Foundation

enum TrialRecapDedupeKey {
    static func make(productID: String, expirationDate: Date) -> String {
        let token = TrialStartDetector.productToken(productID)
        return "recap|\(token)|\(utcStamp(expirationDate))"
    }

    static func utcStamp(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }
}

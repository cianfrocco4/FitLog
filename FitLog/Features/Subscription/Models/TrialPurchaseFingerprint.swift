//
//  TrialPurchaseFingerprint.swift
//  FitLog
//
//  Opaque local fingerprint for a store purchase. Product token + original
//  purchase stamp only — never an App User ID or other account identifier.
//

import Foundation

enum TrialPurchaseFingerprint {
    /// Returns nil when the original purchase date is missing, so conversion
    /// cannot be attributed across an incomplete entitlement snapshot.
    static func make(productID: String, originalPurchaseDate: Date?) -> String? {
        guard let originalPurchaseDate else { return nil }
        let token = TrialStartDetector.productToken(productID)
        let stamp = TrialRecapDedupeKey.utcStamp(originalPurchaseDate)
        return FunnelDedupeKey.digest("trialfp|\(token)|\(stamp)")
    }
}

//
//  LocalBackupFreshnessPresentation.swift
//  FitLog
//
//  Deterministic local-snapshot freshness copy for Data & Integrations.
//  Clock-skewed future timestamps render as Just now.
//

import Foundation

enum LocalBackupFreshnessPresentation {
    static let noneYet = "No local snapshots yet"
    static let justNow = "Last snapshot: Just now"

    /// Relative freshness for the newest on-device snapshot.
    /// `latest == nil` is the empty state. Future timestamps (clock skew) count as Just now.
    static func label(latest: Date?, now: Date = Date()) -> String {
        guard let latest else { return noneYet }
        let elapsed = now.timeIntervalSince(latest)
        if elapsed < 60 {
            return justNow
        }
        if elapsed < 3_600 {
            let minutes = Int(elapsed / 60)
            return "Last snapshot: \(unitPhrase(minutes, singular: "minute", plural: "minutes")) ago"
        }
        if elapsed < 86_400 {
            let hours = Int(elapsed / 3_600)
            return "Last snapshot: \(unitPhrase(hours, singular: "hour", plural: "hours")) ago"
        }
        let days = Int(elapsed / 86_400)
        return "Last snapshot: \(unitPhrase(days, singular: "day", plural: "days")) ago"
    }

    static func accessibilityLabel(latest: Date?, now: Date = Date()) -> String {
        label(latest: latest, now: now)
    }

    private static func unitPhrase(_ value: Int, singular: String, plural: String) -> String {
        let count = max(1, value)
        return count == 1 ? "1 \(singular)" : "\(count) \(plural)"
    }
}

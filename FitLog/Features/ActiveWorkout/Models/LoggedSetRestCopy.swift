//
//  LoggedSetRestCopy.swift
//  FitLog
//
//  Compact rest duration for logged-set table rows. Matches the rest-bar
//  minute/second style without the "Rest: 90s" subtitle #245 removed.
//

import Foundation

enum LoggedSetRestCopy {
    static let emptyCompact = "—"

    /// Examples: `—`, `45s`, `1:10`, `10:00`.
    static func compact(seconds: Int) -> String {
        let total = max(0, seconds)
        guard total > 0 else { return emptyCompact }
        if total >= 60 {
            return String(format: "%d:%02d", total / 60, total % 60)
        }
        return "\(total)s"
    }

    static func accessibilityLabel(seconds: Int) -> String? {
        let total = max(0, seconds)
        guard total > 0 else { return nil }
        if total == 1 { return "1 second rest" }
        if total < 60 { return "\(total) seconds rest" }
        let minutes = total / 60
        let remainder = total % 60
        if remainder == 0 {
            return minutes == 1 ? "1 minute rest" : "\(minutes) minutes rest"
        }
        let minuteWord = minutes == 1 ? "1 minute" : "\(minutes) minutes"
        let secondWord = remainder == 1 ? "1 second" : "\(remainder) seconds"
        return "\(minuteWord), \(secondWord) rest"
    }
}

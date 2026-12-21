//
//  HomeWeekInReviewPolicy.swift
//  FitLog
//
//  Home Week in review is hidden at 0 sessions and never generates insight then.
//

import Foundation

enum HomeWeekInReviewPolicy {
    static let narrativeCharacterCap = 240
    static let bulletCap = 2

    static func shouldShow(sessionsThisWeek: Int) -> Bool {
        sessionsThisWeek > 0
    }

    /// Zero logged sessions this week means Home must not call the weekly insight model.
    static func shouldGenerateInsight(sessionsThisWeek: Int) -> Bool {
        sessionsThisWeek > 0
    }

    static func cappedNarrative(_ text: String, maxCharacters: Int = narrativeCharacterCap) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > maxCharacters else { return trimmed }
        let end = trimmed.index(trimmed.startIndex, offsetBy: maxCharacters)
        var slice = String(trimmed[..<end])
        if let lastSpace = slice.lastIndex(of: " "), lastSpace > slice.startIndex {
            slice = String(slice[..<lastSpace])
        }
        return slice.trimmingCharacters(in: .whitespacesAndNewlines) + "…"
    }

    static func cappedItems(_ items: [String], maxCount: Int = bulletCap) -> [String] {
        Array(items.prefix(max(0, maxCount)))
    }

    static func collapsedSubtitle(sessionsThisWeek: Int, setsThisWeek: Int) -> String {
        let workoutWord = sessionsThisWeek == 1 ? "workout" : "workouts"
        return "\(sessionsThisWeek) \(workoutWord) · \(setsThisWeek) sets"
    }
}

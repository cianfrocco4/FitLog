//
//  RampInInactivityOffer.swift
//  FitLog
//
//  Gentle ≥14-day inactivity offer. Never blocks workout start.
//

import Foundation

enum RampInInactivityOffer {
    static let thresholdDays = 14

    static func gapKey(lastSessionDate: Date, calendar: Calendar = .current) -> String {
        let day = calendar.startOfDay(for: lastSessionDate)
        return String(Int(day.timeIntervalSince1970))
    }

    static func daysSinceLastSession(
        lastSessionDate: Date,
        now: Date,
        calendar: Calendar = .current
    ) -> Int {
        let start = calendar.startOfDay(for: lastSessionDate)
        let end = calendar.startOfDay(for: now)
        return calendar.dateComponents([.day], from: start, to: end).day ?? 0
    }

    static func shouldOffer(
        lastSessionDate: Date?,
        now: Date = Date(),
        isRampActive: Bool,
        dismissedGapKey: String?,
        calendar: Calendar = .current
    ) -> Bool {
        guard !isRampActive, let lastSessionDate else { return false }
        let days = daysSinceLastSession(lastSessionDate: lastSessionDate, now: now, calendar: calendar)
        guard days >= thresholdDays else { return false }
        let key = gapKey(lastSessionDate: lastSessionDate, calendar: calendar)
        return dismissedGapKey != key
    }

    static func lastCompletedSessionDate(from sessions: [WorkoutSession]) -> Date? {
        sessions
            .filter(\.isCompleted)
            .map { $0.endTime ?? $0.startTime }
            .max()
    }
}

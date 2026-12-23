//
//  ConsistencyLockProgressionPolicy.swift
//  FitLog
//
//  Protects progression during an active lock or short planned break.
//  After a pause expires or auto-resumes, comeback-ramp safety still applies
//  to genuinely long hiatuses.
//

import Foundation

enum ConsistencyLockProgressionPolicy {
    /// Calendar-day comeback thresholds stay owned by AdaptiveOverloadEngine.
    static let shortBreakMaximumDays = 13
    static let comebackThresholdDays = 14

    static func isShortPlannedBreak(
        windows: [ConsistencyLockWindow],
        lastPerformed: Date?,
        now: Date,
        calendar: Calendar
    ) -> Bool {
        guard let lastPerformed else { return false }
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: lastPerformed),
            to: calendar.startOfDay(for: now)
        ).day ?? 0
        guard days > 0, days <= shortBreakMaximumDays else { return false }
        return gapIsCoveredByPause(
            from: lastPerformed,
            to: now,
            windows: windows,
            calendar: calendar
        )
    }

    static func suppressesMissedSessionDeload(
        windows: [ConsistencyLockWindow],
        lastPerformed: Date?,
        now: Date,
        calendar: Calendar,
        activeLock: Bool
    ) -> Bool {
        if activeLock { return true }
        return isShortPlannedBreak(
            windows: windows,
            lastPerformed: lastPerformed,
            now: now,
            calendar: calendar
        )
    }

    static func adjustedConsecutiveMissed(
        _ consecutiveMissed: Int,
        windows: [ConsistencyLockWindow],
        lastPerformed: Date?,
        now: Date,
        calendar: Calendar,
        activeLock: Bool
    ) -> Int {
        if suppressesMissedSessionDeload(
            windows: windows,
            lastPerformed: lastPerformed,
            now: now,
            calendar: calendar,
            activeLock: activeLock
        ) {
            return 0
        }
        return consecutiveMissed
    }

    /// Comeback ramps remain in force at 14+ calendar days, even after a pause.
    static func preservesComebackRamp(daysSinceLastPerformed: Int?) -> Bool {
        guard let days = daysSinceLastPerformed else { return false }
        return days >= comebackThresholdDays
    }

    private static func gapIsCoveredByPause(
        from lastPerformed: Date,
        to now: Date,
        windows: [ConsistencyLockWindow],
        calendar: Calendar
    ) -> Bool {
        guard var cursor = calendar.date(
            byAdding: .day,
            value: 1,
            to: calendar.startOfDay(for: lastPerformed)
        ) else {
            return false
        }
        let end = calendar.startOfDay(for: now)
        let bridging = ConsistencyLockCalendar.bridgingDays(
            windows: windows,
            trainedDays: [calendar.startOfDay(for: lastPerformed)],
            asOf: now,
            calendar: calendar
        )
        var sawPaused = false
        while cursor < end {
            if bridging.contains(cursor) {
                sawPaused = true
            } else {
                return false
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return sawPaused
    }
}

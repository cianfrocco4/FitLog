//
//  ConsistencyLockStreakEngine.swift
//  FitLog
//
//  Bridges paused windows in existing consecutive-day and consecutive-week
//  streak walks. Paused days freeze the count; they never add fake workouts.
//

import Foundation

enum ConsistencyLockStreakEngine {
    /// Same grace as the Home day-streak walk: today if trained,
    /// otherwise yesterday, then walk backward. Bridging days skip without
    /// incrementing. Unpaused untrained days still break the streak.
    static func dayStreak(
        trainedDays: Set<Date>,
        windows: [ConsistencyLockWindow],
        referenceDate: Date,
        calendar: Calendar,
        allowsYesterdayGrace: Bool = true
    ) -> Int {
        let trained = Set(trainedDays.map { calendar.startOfDay(for: $0) })
        guard !trained.isEmpty else { return 0 }

        let today = calendar.startOfDay(for: referenceDate)
        let bridging = ConsistencyLockCalendar.bridgingDays(
            windows: windows,
            trainedDays: trained,
            asOf: referenceDate,
            calendar: calendar
        )

        let anchor: Date
        if trained.contains(today) || bridging.contains(today) {
            anchor = today
        } else if allowsYesterdayGrace {
            anchor = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        } else {
            anchor = today
        }

        var streak = 0
        var cursor = anchor
        var steps = 0
        while steps < 4_000 {
            steps += 1
            if trained.contains(cursor) {
                streak += 1
            } else if bridging.contains(cursor) {
                // Freeze / bridge: do not increment and do not break.
            } else {
                break
            }
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return streak
    }

    /// Same walk as the Home week-consistency streak. A week with no
    /// workouts bridges when every elapsed day is paused or an adjacent rest day.
    static func weekStreak(
        trainedDays: Set<Date>,
        windows: [ConsistencyLockWindow],
        referenceDate: Date,
        calendar: Calendar
    ) -> Int {
        let trained = Set(trainedDays.map { calendar.startOfDay(for: $0) })
        guard !trained.isEmpty else { return 0 }

        let bridging = ConsistencyLockCalendar.bridgingDays(
            windows: windows,
            trainedDays: trained,
            asOf: referenceDate,
            calendar: calendar
        )
        let today = calendar.startOfDay(for: referenceDate)

        var streak = 0
        var cursor = today
        while true {
            let weekDays = daysInWeek(containing: cursor, calendar: calendar)
            let elapsed = weekDays.filter { $0 <= today }
            let trainedThisWeek = elapsed.contains { trained.contains($0) }
            if trainedThisWeek {
                streak += 1
            } else if !elapsed.isEmpty, elapsed.allSatisfy({ bridging.contains($0) }) {
                // Bridged pause week: keep walking without incrementing.
            } else {
                break
            }
            guard let previous = calendar.date(byAdding: .weekOfYear, value: -1, to: cursor) else { break }
            cursor = calendar.startOfDay(for: previous)
        }
        return streak
    }

    private static func daysInWeek(containing date: Date, calendar: Calendar) -> [Date] {
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: date) else {
            return [calendar.startOfDay(for: date)]
        }
        var days: [Date] = []
        var cursor = calendar.startOfDay(for: interval.start)
        while cursor < interval.end {
            days.append(cursor)
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return days
    }
}

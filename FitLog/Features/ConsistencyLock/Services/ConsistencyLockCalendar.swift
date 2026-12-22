//
//  ConsistencyLockCalendar.swift
//  FitLog
//
//  Calendar-day coverage for pause windows, including adjacent rest-day bridging.
//

import Foundation

enum ConsistencyLockCalendar {
    static func dayKey(for date: Date, calendar: Calendar) -> String {
        let day = calendar.startOfDay(for: date)
        let year = calendar.component(.year, from: day)
        let month = calendar.component(.month, from: day)
        let value = calendar.component(.day, from: day)
        return String(format: "%04d-%02d-%02d", year, month, value)
    }

    static func date(fromDayKey key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]) else {
            return nil
        }
        var components = DateComponents()
        components.calendar = calendar
        components.timeZone = calendar.timeZone
        components.year = year
        components.month = month
        components.day = day
        guard let date = calendar.date(from: components) else { return nil }
        return calendar.startOfDay(for: date)
    }

    static func resolvedStart(of window: ConsistencyLockWindow, calendar: Calendar) -> Date {
        date(fromDayKey: window.startDayKey, calendar: calendar) ?? calendar.startOfDay(for: window.startDate)
    }

    static func resolvedPlannedEnd(of window: ConsistencyLockWindow, calendar: Calendar) -> Date? {
        if let key = window.plannedEndDayKey {
            return date(fromDayKey: key, calendar: calendar)
        }
        return window.plannedEndDate.map { calendar.startOfDay(for: $0) }
    }

    static func resolvedEndedDay(of window: ConsistencyLockWindow, calendar: Calendar) -> Date? {
        if let key = window.endedDayKey {
            return date(fromDayKey: key, calendar: calendar)
        }
        return window.endedAt.map { calendar.startOfDay(for: $0) }
    }

    /// Inclusive start-of-day through exclusive end-of-coverage for a window.
    static func coverage(
        of window: ConsistencyLockWindow,
        asOf now: Date,
        calendar: Calendar
    ) -> (start: Date, endExclusive: Date)? {
        let start = resolvedStart(of: window, calendar: calendar)
        let endExclusive: Date
        if let endedDay = resolvedEndedDay(of: window, calendar: calendar) {
            endExclusive = endedDay
        } else if let planned = resolvedPlannedEnd(of: window, calendar: calendar),
                  calendar.startOfDay(for: now) > planned {
            guard let dayAfterPlanned = calendar.date(
                byAdding: .day,
                value: 1,
                to: planned
            ) else {
                return nil
            }
            endExclusive = dayAfterPlanned
        } else {
            guard let dayAfterNow = calendar.date(
                byAdding: .day,
                value: 1,
                to: calendar.startOfDay(for: now)
            ) else {
                return nil
            }
            endExclusive = dayAfterNow
        }
        guard endExclusive > start else { return nil }
        return (start, endExclusive)
    }

    static func pausedDays(
        windows: [ConsistencyLockWindow],
        asOf now: Date,
        calendar: Calendar
    ) -> Set<Date> {
        var days = Set<Date>()
        for window in windows {
            guard let range = coverage(of: window, asOf: now, calendar: calendar) else { continue }
            var cursor = range.start
            while cursor < range.endExclusive {
                days.insert(cursor)
                guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
                cursor = next
            }
        }
        return days
    }

    static func isPaused(
        _ day: Date,
        windows: [ConsistencyLockWindow],
        asOf now: Date,
        calendar: Calendar
    ) -> Bool {
        pausedDays(windows: windows, asOf: now, calendar: calendar)
            .contains(calendar.startOfDay(for: day))
    }

    /// Paused days plus untrained rest days immediately before or after a pause.
    static func bridgingDays(
        windows: [ConsistencyLockWindow],
        trainedDays: Set<Date>,
        asOf now: Date,
        calendar: Calendar
    ) -> Set<Date> {
        let paused = pausedDays(windows: windows, asOf: now, calendar: calendar)
        let trained = Set(trainedDays.map { calendar.startOfDay(for: $0) })
        var bridging = paused
        for day in paused {
            if let previous = calendar.date(byAdding: .day, value: -1, to: day) {
                let start = calendar.startOfDay(for: previous)
                if !trained.contains(start) {
                    bridging.insert(start)
                }
            }
            if let next = calendar.date(byAdding: .day, value: 1, to: day) {
                let start = calendar.startOfDay(for: next)
                if !trained.contains(start) {
                    bridging.insert(start)
                }
            }
        }
        return bridging
    }

    static func normalizedWindows(
        _ windows: [ConsistencyLockWindow],
        calendar: Calendar
    ) -> [ConsistencyLockWindow] {
        let cleaned = windows.map { window -> ConsistencyLockWindow in
            var next = window.rehydrated(using: calendar)
            next.startDate = resolvedStart(of: next, calendar: calendar)
            if let planned = resolvedPlannedEnd(of: next, calendar: calendar) {
                next.plannedEndDate = planned
            }
            return next.stamped(using: calendar)
        }
        .sorted { $0.startDate < $1.startDate }

        var merged: [ConsistencyLockWindow] = []
        for window in cleaned {
            guard var last = merged.last else {
                merged.append(window)
                continue
            }
            if shouldMerge(last, window, calendar: calendar) {
                last.plannedEndDate = later(last.plannedEndDate, window.plannedEndDate)
                last.endedAt = mergedEndedAt(last, window)
                last.startedAt = min(last.startedAt, window.startedAt)
                if last.note == nil {
                    last.note = window.note
                }
                merged[merged.count - 1] = last.stamped(using: calendar)
            } else {
                merged.append(window)
            }
        }
        return merged
    }

    private static func shouldMerge(
        _ lhs: ConsistencyLockWindow,
        _ rhs: ConsistencyLockWindow,
        calendar: Calendar
    ) -> Bool {
        let leftEnd = mergeBoundary(lhs, calendar: calendar)
        let rightStart = resolvedStart(of: rhs, calendar: calendar)
        guard let dayAfterLeft = calendar.date(byAdding: .day, value: 1, to: leftEnd) else {
            return rightStart <= leftEnd
        }
        return rightStart <= dayAfterLeft
    }

    private static func mergeBoundary(_ window: ConsistencyLockWindow, calendar: Calendar) -> Date {
        if let endedDay = resolvedEndedDay(of: window, calendar: calendar) {
            return calendar.date(byAdding: .day, value: -1, to: endedDay) ?? endedDay
        }
        if let planned = resolvedPlannedEnd(of: window, calendar: calendar) {
            return planned
        }
        return resolvedStart(of: window, calendar: calendar)
    }

    private static func later(_ lhs: Date?, _ rhs: Date?) -> Date? {
        switch (lhs, rhs) {
        case let (l?, r?): return max(l, r)
        case let (l?, nil): return l
        case let (nil, r?): return r
        case (nil, nil): return nil
        }
    }

    private static func mergedEndedAt(
        _ lhs: ConsistencyLockWindow,
        _ rhs: ConsistencyLockWindow
    ) -> Date? {
        if lhs.endedAt == nil || rhs.endedAt == nil {
            return nil
        }
        return max(lhs.endedAt ?? .distantPast, rhs.endedAt ?? .distantPast)
    }
}

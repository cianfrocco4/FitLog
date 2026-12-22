//
//  ConsistencyLockCalendar.swift
//  FitLog
//
//  Calendar-day coverage for pause windows, including adjacent rest-day bridging.
//

import Foundation

enum ConsistencyLockCalendar {
    /// Inclusive start-of-day through exclusive end-of-coverage for a window.
    static func coverage(
        of window: ConsistencyLockWindow,
        asOf now: Date,
        calendar: Calendar
    ) -> (start: Date, endExclusive: Date)? {
        let start = calendar.startOfDay(for: window.startDate)
        let endExclusive: Date
        if let endedAt = window.endedAt {
            endExclusive = calendar.startOfDay(for: endedAt)
        } else if let planned = window.plannedEndDate,
                  calendar.startOfDay(for: now) > calendar.startOfDay(for: planned) {
            guard let dayAfterPlanned = calendar.date(
                byAdding: .day,
                value: 1,
                to: calendar.startOfDay(for: planned)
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
            var next = window.sanitized()
            next.startDate = calendar.startOfDay(for: window.startDate)
            if let planned = window.plannedEndDate {
                next.plannedEndDate = calendar.startOfDay(for: planned)
            }
            return next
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
                if last.note == nil {
                    last.note = window.note
                }
                merged[merged.count - 1] = last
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
        let rightStart = calendar.startOfDay(for: rhs.startDate)
        guard let dayAfterLeft = calendar.date(byAdding: .day, value: 1, to: leftEnd) else {
            return rightStart <= leftEnd
        }
        return rightStart <= dayAfterLeft
    }

    private static func mergeBoundary(_ window: ConsistencyLockWindow, calendar: Calendar) -> Date {
        if let endedAt = window.endedAt {
            let endedDay = calendar.startOfDay(for: endedAt)
            return calendar.date(byAdding: .day, value: -1, to: endedDay) ?? endedDay
        }
        if let planned = window.plannedEndDate {
            return calendar.startOfDay(for: planned)
        }
        return calendar.startOfDay(for: window.startDate)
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

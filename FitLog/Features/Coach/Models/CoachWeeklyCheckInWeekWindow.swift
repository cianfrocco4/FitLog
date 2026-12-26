//
//  CoachWeeklyCheckInWeekWindow.swift
//  FitLog
//
//  ISO week windows for Coach weekly check-in. Matches weekly recap: Monday–Sunday
//  weeks, and Mon–Sat still review the week that ended on the most recent Sunday.
//

import Foundation

enum CoachWeeklyCheckInWeekWindow {
    static func isoCalendar(from calendar: Calendar) -> Calendar {
        WeeklyRecapAvailability.isoCalendar(from: calendar)
    }

    static func weekKey(for date: Date, calendar: Calendar) -> String {
        WeeklyRecapAvailability.weekKey(for: date, calendar: calendar)
    }

    /// ISO week being summarized. Sunday uses the week ending today; Monday–Saturday
    /// use the week that ended on the most recent Sunday.
    static func reviewedWeekContaining(
        now: Date,
        calendar: Calendar
    ) -> Date {
        let iso = isoCalendar(from: calendar)
        let weekday = iso.component(.weekday, from: now)
        if weekday == 1 {
            return now
        }
        return lastSunday(before: now, calendar: iso)
    }

    static func priorWeekContaining(
        now: Date,
        calendar: Calendar
    ) -> Date {
        let iso = isoCalendar(from: calendar)
        let reviewed = reviewedWeekContaining(now: now, calendar: calendar)
        return iso.date(byAdding: .day, value: -7, to: reviewed) ?? reviewed
    }

    static func interval(
        containing date: Date,
        calendar: Calendar
    ) -> DateInterval? {
        isoCalendar(from: calendar).dateInterval(of: .weekOfYear, for: date)
    }

    /// Inclusive local date range for the reviewed ISO week, e.g. `Dec 14–20`.
    static func rangeLine(
        weekContaining date: Date,
        calendar: Calendar
    ) -> String {
        let iso = isoCalendar(from: calendar)
        guard let interval = interval(containing: date, calendar: calendar) else { return "" }
        let startDay = iso.startOfDay(for: interval.start)
        let lastDay: Date
        if interval.end > interval.start,
           let previous = iso.date(byAdding: .second, value: -1, to: interval.end) {
            lastDay = iso.startOfDay(for: previous)
        } else {
            lastDay = startDay
        }

        let formatter = DateFormatter()
        formatter.calendar = iso
        formatter.timeZone = iso.timeZone
        formatter.locale = calendar.locale ?? Locale.autoupdatingCurrent

        if iso.isDate(startDay, inSameDayAs: lastDay) {
            formatter.setLocalizedDateFormatFromTemplate("MMM d")
            return formatter.string(from: startDay)
        }

        let sameMonth = iso.component(.month, from: startDay) == iso.component(.month, from: lastDay)
            && iso.component(.year, from: startDay) == iso.component(.year, from: lastDay)
        if sameMonth {
            formatter.setLocalizedDateFormatFromTemplate("MMM d")
            let start = formatter.string(from: startDay)
            formatter.setLocalizedDateFormatFromTemplate("d")
            let end = formatter.string(from: lastDay)
            return "\(start)–\(end)"
        }

        formatter.setLocalizedDateFormatFromTemplate("MMM d")
        return "\(formatter.string(from: startDay))–\(formatter.string(from: lastDay))"
    }

    private static func lastSunday(before now: Date, calendar: Calendar) -> Date {
        let weekday = calendar.component(.weekday, from: now)
        let daysBack = weekday == 1 ? 7 : weekday - 1
        return calendar.date(byAdding: .day, value: -daysBack, to: now) ?? now
    }
}

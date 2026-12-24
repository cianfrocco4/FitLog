//
//  WeeklyRecapAvailability.swift
//  FitLog
//
//  Sunday-evening window, ISO-week keys, and the recap week being summarized.
//

import Foundation

enum WeeklyRecapAvailability {
    static let sundayEveningHour = 18
    /// Sunday 18:00 through Wednesday 23:59 local time.
    static let windowWeekdays: Set<Int> = [1, 2, 3, 4]

    static func isoCalendar(from calendar: Calendar = .current) -> Calendar {
        var iso = Calendar(identifier: .iso8601)
        iso.timeZone = calendar.timeZone
        iso.locale = calendar.locale
        return iso
    }

    static func weekKey(for date: Date, calendar: Calendar = .current) -> String {
        TrainingProgramState.isoWeekKey(for: date, calendar: isoCalendar(from: calendar))
    }

    /// Sunday evening recap covers the ISO week that ends that Sunday.
    /// Monday–Wednesday still recap the week that just closed.
    static func recapWeekContaining(
        now: Date,
        calendar: Calendar = .current
    ) -> Date {
        let iso = isoCalendar(from: calendar)
        let weekday = iso.component(.weekday, from: now)
        if weekday == 1 {
            return now
        }
        if windowWeekdays.contains(weekday), weekday != 1 {
            return iso.date(byAdding: .day, value: -1, to: now) ?? now
        }
        return lastSunday(before: now, calendar: iso)
    }

    static func isInAvailabilityWindow(
        now: Date,
        calendar: Calendar = .current
    ) -> Bool {
        let iso = isoCalendar(from: calendar)
        let weekday = iso.component(.weekday, from: now)
        guard windowWeekdays.contains(weekday) else { return false }
        if weekday == 1 {
            return iso.component(.hour, from: now) >= sundayEveningHour
        }
        return true
    }

    static func shouldShowHomeBanner(
        now: Date,
        calendar: Calendar = .current,
        isDismissed: Bool
    ) -> Bool {
        isInAvailabilityWindow(now: now, calendar: calendar) && !isDismissed
    }

    /// Next instant Home should recompute banner visibility: Sunday 18:00 or Thursday 00:00.
    static func nextBannerRefreshDate(
        after now: Date,
        calendar: Calendar = .current
    ) -> Date {
        let iso = isoCalendar(from: calendar)
        let sundayEvening = nextSundayEvening(after: now, calendar: calendar)
        guard isInAvailabilityWindow(now: now, calendar: calendar) else {
            return sundayEvening
        }
        let weekday = iso.component(.weekday, from: now)
        let daysUntilThursday = weekday == 5 ? 7 : (5 - weekday + 7) % 7
        let thursdayStart = iso.date(
            byAdding: .day,
            value: daysUntilThursday,
            to: iso.startOfDay(for: now)
        ) ?? sundayEvening
        return min(thursdayStart, sundayEvening)
    }

    static func nextSundayEvening(
        after now: Date,
        calendar: Calendar = .current
    ) -> Date {
        let iso = isoCalendar(from: calendar)
        let todayEvening = sundayEveningDate(on: now, calendar: iso)
        let weekday = iso.component(.weekday, from: now)
        if weekday == 1, now < todayEvening {
            return todayEvening
        }
        let daysUntilSunday = weekday == 1 ? 7 : (1 - weekday + 7) % 7
        let sunday = iso.date(byAdding: .day, value: daysUntilSunday, to: iso.startOfDay(for: now)) ?? now
        return sundayEveningDate(on: sunday, calendar: iso)
    }

    static func sundayEveningDate(on day: Date, calendar: Calendar) -> Date {
        var components = calendar.dateComponents([.year, .month, .day], from: day)
        components.hour = sundayEveningHour
        components.minute = 0
        components.second = 0
        return calendar.date(from: components) ?? day
    }

    private static func lastSunday(before now: Date, calendar: Calendar) -> Date {
        let weekday = calendar.component(.weekday, from: now)
        let daysBack = weekday == 1 ? 7 : weekday - 1
        return calendar.date(byAdding: .day, value: -daysBack, to: now) ?? now
    }
}

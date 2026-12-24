//
//  PlanScheduleFocus.swift
//  FitLog
//
//  Keeps the week-first Schedule list and month drawer on the same focused week.
//

import Foundation

enum PlanScheduleFocus {
    static func monthStart(for date: Date, calendar: Calendar = .current) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? calendar.startOfDay(for: date)
    }

    static func weekAnchor(visibleMonth: Date, today: Date, calendar: Calendar = .current) -> Date {
        if calendar.isDate(today, equalTo: visibleMonth, toGranularity: .month) {
            return calendar.startOfDay(for: today)
        }
        return monthStart(for: visibleMonth, calendar: calendar)
    }

    static func weekReferenceDate(
        offset: Int,
        visibleMonth: Date,
        today: Date,
        calendar: Calendar = .current
    ) -> Date {
        let anchor = weekAnchor(visibleMonth: visibleMonth, today: today, calendar: calendar)
        return calendar.date(byAdding: .weekOfYear, value: offset, to: anchor) ?? anchor
    }

    static func weekOffset(
        focusing date: Date,
        visibleMonth: Date,
        today: Date,
        calendar: Calendar = .current
    ) -> Int {
        let anchor = weekAnchor(visibleMonth: visibleMonth, today: today, calendar: calendar)
        guard
            let anchorWeek = calendar.dateInterval(of: .weekOfYear, for: anchor)?.start,
            let targetWeek = calendar.dateInterval(of: .weekOfYear, for: date)?.start
        else {
            return 0
        }
        let days = calendar.dateComponents([.day], from: anchorWeek, to: targetWeek).day ?? 0
        return days / 7
    }

    static func daysInWeek(containing date: Date, calendar: Calendar = .current) -> [Date] {
        TrainingProgramState.orderedCalendarDaysInWeek(containing: date, calendar: calendar)
    }

    /// After moving the focused week, keep the month drawer on a month that contains that week.
    static func visibleMonthAfterFocusingWeek(
        weekDate: Date,
        calendar: Calendar = .current
    ) -> Date {
        monthStart(for: weekDate, calendar: calendar)
    }
}

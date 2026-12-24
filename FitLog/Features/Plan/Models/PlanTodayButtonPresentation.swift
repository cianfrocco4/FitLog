//
//  PlanTodayButtonPresentation.swift
//  FitLog
//
//  Trailing Plan "Today" jump: visible only when tapping it would move the
//  Schedule week or month back to the current day.
//

import Foundation

enum PlanTodayButtonPresentation {
    static let title = "Today"
    static let accessibilityHint = "Shows this week and the month containing today"

    /// Show Today on Schedule when the week strip is off the current week, or
    /// when the month drawer is browsing a month other than today's.
    static func isVisible(
        segment: PlanTabSegment,
        weekStripWeekOffset: Int,
        isMonthDrawerExpanded: Bool,
        visibleMonth: Date,
        today: Date,
        calendar: Calendar = .current
    ) -> Bool {
        guard segment == .schedule else { return false }

        if !isViewingCurrentWeek(
            weekStripWeekOffset: weekStripWeekOffset,
            visibleMonth: visibleMonth,
            today: today,
            calendar: calendar
        ) {
            return true
        }

        if isMonthDrawerExpanded,
           !calendar.isDate(visibleMonth, equalTo: today, toGranularity: .month) {
            return true
        }

        return false
    }

    static func isViewingCurrentWeek(
        weekStripWeekOffset: Int,
        visibleMonth: Date,
        today: Date,
        calendar: Calendar = .current
    ) -> Bool {
        let focused = PlanScheduleFocus.weekReferenceDate(
            offset: weekStripWeekOffset,
            visibleMonth: visibleMonth,
            today: today,
            calendar: calendar
        )
        return calendar.isDate(focused, equalTo: today, toGranularity: .weekOfYear)
    }
}

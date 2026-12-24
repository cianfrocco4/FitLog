//
//  PlanScheduleFocusTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct PlanScheduleFocusTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        calendar.firstWeekday = 1
        return calendar
    }()

    @Test func focusingNextWeekAcrossMonthBoundary_keepsOffsetOnThatWeek() {
        let today = date(2026, 12, 30)
        let nextWeek = date(2027, 1, 6)
        let nextMonth = PlanScheduleFocus.visibleMonthAfterFocusingWeek(weekDate: nextWeek, calendar: calendar)
        #expect(calendar.component(.month, from: nextMonth) == 1)
        #expect(calendar.component(.year, from: nextMonth) == 2027)

        let offset = PlanScheduleFocus.weekOffset(
            focusing: nextWeek,
            visibleMonth: nextMonth,
            today: today,
            calendar: calendar
        )
        let focused = PlanScheduleFocus.weekReferenceDate(
            offset: offset,
            visibleMonth: nextMonth,
            today: today,
            calendar: calendar
        )
        #expect(calendar.isDate(focused, equalTo: nextWeek, toGranularity: .weekOfYear))
    }

    @Test func currentWeekDays_ignoreABrowsedOffset() {
        let today = date(2026, 12, 24)
        let current = PlanScheduleFocus.daysInWeek(containing: today, calendar: calendar)
        let browsed = PlanScheduleFocus.daysInWeek(containing: date(2027, 1, 7), calendar: calendar)
        #expect(current.count == 7)
        #expect(browsed.count == 7)
        #expect(current.first != browsed.first)
        #expect(current.contains { calendar.isDate($0, inSameDayAs: today) })
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        return calendar.date(from: components) ?? Date(timeIntervalSince1970: 0)
    }
}

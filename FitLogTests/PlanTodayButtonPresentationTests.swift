//
//  PlanTodayButtonPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct PlanTodayButtonPresentationTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        calendar.firstWeekday = 1
        return calendar
    }()

    @Test func currentWeekAndMonth_hidesTodayOnSchedule() {
        let today = date(2026, 12, 24)
        let visibleMonth = PlanScheduleFocus.monthStart(for: today, calendar: calendar)

        #expect(
            PlanTodayButtonPresentation.isVisible(
                segment: .schedule,
                weekStripWeekOffset: 0,
                isMonthDrawerExpanded: false,
                visibleMonth: visibleMonth,
                today: today,
                calendar: calendar
            ) == false
        )
        #expect(
            PlanTodayButtonPresentation.isVisible(
                segment: .schedule,
                weekStripWeekOffset: 0,
                isMonthDrawerExpanded: true,
                visibleMonth: visibleMonth,
                today: today,
                calendar: calendar
            ) == false
        )
    }

    @Test func currentWeekSpanningPreviousMonth_hidesTodayWhenDrawerShowsTodaysMonth() {
        let today = date(2026, 12, 1)
        let visibleMonth = PlanScheduleFocus.monthStart(for: today, calendar: calendar)
        let weekDays = PlanScheduleFocus.daysInWeek(containing: today, calendar: calendar)

        #expect(weekDays.contains { calendar.component(.month, from: $0) == 11 })
        #expect(
            PlanTodayButtonPresentation.isViewingCurrentWeek(
                weekStripWeekOffset: 0,
                visibleMonth: visibleMonth,
                today: today,
                calendar: calendar
            )
        )
        #expect(
            PlanTodayButtonPresentation.isVisible(
                segment: .schedule,
                weekStripWeekOffset: 0,
                isMonthDrawerExpanded: true,
                visibleMonth: visibleMonth,
                today: today,
                calendar: calendar
            ) == false
        )
    }

    @Test func offsetWeek_showsTodayOnSchedule() {
        let today = date(2026, 12, 24)
        let visibleMonth = PlanScheduleFocus.monthStart(for: today, calendar: calendar)

        #expect(
            PlanTodayButtonPresentation.isVisible(
                segment: .schedule,
                weekStripWeekOffset: 1,
                isMonthDrawerExpanded: false,
                visibleMonth: visibleMonth,
                today: today,
                calendar: calendar
            )
        )
        #expect(
            PlanTodayButtonPresentation.isVisible(
                segment: .schedule,
                weekStripWeekOffset: -1,
                isMonthDrawerExpanded: true,
                visibleMonth: visibleMonth,
                today: today,
                calendar: calendar
            )
        )
    }

    @Test func offsetMonth_showsTodayWhileBrowsingTheMonthDrawer() {
        let today = date(2026, 12, 24)
        let nextMonth = date(2027, 1, 1)

        #expect(
            PlanTodayButtonPresentation.isVisible(
                segment: .schedule,
                weekStripWeekOffset: 0,
                isMonthDrawerExpanded: true,
                visibleMonth: nextMonth,
                today: today,
                calendar: calendar
            )
        )
        #expect(
            PlanTodayButtonPresentation.isVisible(
                segment: .schedule,
                weekStripWeekOffset: 0,
                isMonthDrawerExpanded: true,
                visibleMonth: date(2026, 11, 1),
                today: today,
                calendar: calendar
            )
        )
    }

    @Test func monthDrawerClosedOnAnotherMonth_stillShowsTodayWhenWeekIsNotCurrent() {
        let today = date(2026, 12, 24)
        let nextMonth = date(2027, 1, 1)

        #expect(
            PlanTodayButtonPresentation.isViewingCurrentWeek(
                weekStripWeekOffset: 0,
                visibleMonth: nextMonth,
                today: today,
                calendar: calendar
            ) == false
        )
        #expect(
            PlanTodayButtonPresentation.isVisible(
                segment: .schedule,
                weekStripWeekOffset: 0,
                isMonthDrawerExpanded: false,
                visibleMonth: nextMonth,
                today: today,
                calendar: calendar
            )
        )
    }

    @Test func programsSegment_hidesTodayEvenWhenWeekOrMonthIsOffset() {
        let today = date(2026, 12, 24)
        let visibleMonth = PlanScheduleFocus.monthStart(for: today, calendar: calendar)

        #expect(
            PlanTodayButtonPresentation.isVisible(
                segment: .programsAndRoutines,
                weekStripWeekOffset: 0,
                isMonthDrawerExpanded: false,
                visibleMonth: visibleMonth,
                today: today,
                calendar: calendar
            ) == false
        )
        #expect(
            PlanTodayButtonPresentation.isVisible(
                segment: .programsAndRoutines,
                weekStripWeekOffset: 2,
                isMonthDrawerExpanded: true,
                visibleMonth: date(2027, 1, 1),
                today: today,
                calendar: calendar
            ) == false
        )
    }

    @Test func todayCopy_usesPlainLabelAndExistingJumpHint() {
        #expect(PlanTodayButtonPresentation.title == "Today")
        #expect(
            PlanTodayButtonPresentation.accessibilityHint
                == "Shows this week and the month containing today"
        )
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        return calendar.date(from: components) ?? Date(timeIntervalSince1970: 0)
    }
}

//
//  PlanSchedulePresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct PlanSchedulePresentationTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return calendar
    }()

    @Test func loggedToday_usesDoneTodayAndCheckmark() {
        #expect(PlanSchedulePresentation.statusLabel(.logged, isToday: true) == "Done today")
        #expect(PlanSchedulePresentation.statusSystemImage(.logged) == "checkmark.circle.fill")
        #expect(PlanSchedulePresentation.statusEmphasis(.logged) == .success)
        #expect(PlanSchedulePresentation.completedSectionTitle(isToday: true) == "Logged today")
        #expect(PlanSchedulePresentation.rowOpacity(isPast: false, status: .logged) == 1)
    }

    @Test func loggedPast_keepsCheckmarkVisible() {
        #expect(PlanSchedulePresentation.statusLabel(.logged, isToday: false) == "Logged")
        #expect(PlanSchedulePresentation.statusLabel(.logged) == "Logged")
        #expect(PlanSchedulePresentation.completedSectionTitle(isToday: false) == "Completed")
        #expect(PlanSchedulePresentation.rowOpacity(isPast: true, status: .logged) == 1)
    }

    @Test func missedAndRest_stayDimmedWhenPast() {
        #expect(PlanSchedulePresentation.rowOpacity(isPast: true, status: .missedWorkout) == 0.72)
        #expect(PlanSchedulePresentation.rowOpacity(isPast: true, status: .rest) == 0.72)
        #expect(PlanSchedulePresentation.rowOpacity(isPast: false, status: .plannedWorkout) == 1)
        #expect(PlanSchedulePresentation.statusSystemImage(.missedWorkout) == "exclamationmark.circle.fill")
        #expect(PlanSchedulePresentation.statusEmphasis(.missedWorkout) == .caution)
        #expect(PlanSchedulePresentation.statusEmphasis(.plannedWorkout) == .accent)
    }

    @Test func startAction_relabelsAfterLogging() {
        #expect(PlanSchedulePresentation.startActionTitle(alreadyLogged: false) == "Start workout")
        #expect(PlanSchedulePresentation.startActionTitle(alreadyLogged: true) == "Start another workout")
    }

    @Test func weekList_keepsStatusGlyphsForEveryState() {
        #expect(PlanSchedulePresentation.statusSystemImage(.rest) == "moon.zzz.fill")
        #expect(PlanSchedulePresentation.statusSystemImage(.unscheduled) == "minus")
        #expect(PlanSchedulePresentation.statusSystemImage(.plannedWorkout) == "dumbbell.fill")
        #expect(PlanSchedulePresentation.statusEmphasis(.rest) == .secondary)
    }

    @Test func accessibilityLabel_callsOutDoneToday() {
        let today = date(2026, 12, 24)
        let label = PlanSchedulePresentation.accessibilityLabel(
            date: today,
            isToday: true,
            title: "Push A",
            status: .logged
        )
        #expect(label.contains("Today"))
        #expect(label.contains("Push A"))
        #expect(label.contains("Done today"))
    }

    @Test func a11yIdentifiers_coverWeekRowAndDaySheet() {
        #expect(FitLogA11yID.planTodayLogged == "fitlog.plan.todayLogged")
        #expect(FitLogA11yID.planDayLogged == "fitlog.plan.day.logged")
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        return calendar.date(from: components) ?? Date(timeIntervalSince1970: 0)
    }
}

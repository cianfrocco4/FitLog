//
//  HomeWeeklyRhythmPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct HomeWeeklyRhythmPresentationTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2
        return calendar
    }

    @Test func dayStates_coverCompletedPlannedTodayPausedAndRest() {
        #expect(
            HomeWeeklyRhythmPresentation.dayState(
                isToday: false,
                schedule: .planned,
                hasCompletedWorkout: true,
                isPaused: false
            ) == .completed
        )
        #expect(
            HomeWeeklyRhythmPresentation.dayState(
                isToday: false,
                schedule: .planned,
                hasCompletedWorkout: false,
                isPaused: false
            ) == .planned
        )
        #expect(
            HomeWeeklyRhythmPresentation.dayState(
                isToday: true,
                schedule: .planned,
                hasCompletedWorkout: true,
                isPaused: false
            ) == .todayCompleted
        )
        #expect(
            HomeWeeklyRhythmPresentation.dayState(
                isToday: true,
                schedule: .planned,
                hasCompletedWorkout: false,
                isPaused: false
            ) == .todayPlanned
        )
        #expect(
            HomeWeeklyRhythmPresentation.dayState(
                isToday: true,
                schedule: .rest,
                hasCompletedWorkout: false,
                isPaused: false
            ) == .todayRest
        )
        #expect(
            HomeWeeklyRhythmPresentation.dayState(
                isToday: false,
                schedule: .planned,
                hasCompletedWorkout: false,
                isPaused: true
            ) == .paused
        )
        #expect(
            HomeWeeklyRhythmPresentation.dayState(
                isToday: true,
                schedule: .planned,
                hasCompletedWorkout: false,
                isPaused: true
            ) == .todayPaused
        )
        #expect(
            HomeWeeklyRhythmPresentation.dayState(
                isToday: false,
                schedule: .unscheduled,
                hasCompletedWorkout: false,
                isPaused: false
            ) == .rest
        )
        #expect(
            HomeWeeklyRhythmPresentation.dayState(
                isToday: false,
                schedule: .rest,
                hasCompletedWorkout: false,
                isPaused: false
            ) == .rest
        )
    }

    @Test func completedWorkout_winsOverPausedAndTodayFlags() {
        #expect(
            HomeWeeklyRhythmPresentation.dayState(
                isToday: false,
                schedule: .planned,
                hasCompletedWorkout: true,
                isPaused: true
            ) == .completed
        )
        #expect(
            HomeWeeklyRhythmPresentation.dayState(
                isToday: true,
                schedule: .rest,
                hasCompletedWorkout: true,
                isPaused: true
            ) == .todayCompleted
        )
    }

    @Test func weekInputs_followCalendarWeekBoundaries() {
        let wednesday = day(2026, 12, 23)
        let inputs = HomeWeeklyRhythmPresentation.weekInputs(
            now: wednesday,
            calendar: calendar,
            schedule: { date in
                let weekday = self.calendar.component(.weekday, from: date)
                return weekday == 2 || weekday == 4 || weekday == 6 ? .workout(.workout(UUID())) : .rest
            },
            completedSessionDates: [day(2026, 12, 21)],
            pausedDays: [day(2026, 12, 22)]
        )

        #expect(inputs.count == 7)
        #expect(calendar.component(.weekday, from: inputs[0].date) == 2)
        #expect(calendar.isDate(inputs[0].date, inSameDayAs: day(2026, 12, 21)))
        #expect(calendar.isDate(inputs[6].date, inSameDayAs: day(2026, 12, 27)))
        #expect(inputs[0].hasCompletedWorkout)
        #expect(inputs[0].schedule == .planned)
        #expect(inputs[1].isPaused)
        #expect(inputs[1].schedule == .rest)
        #expect(inputs[2].schedule == .planned)
    }

    @Test func emptyNewUser_marksEveryDayRestIncludingToday() {
        let today = day(2026, 12, 24)
        let inputs = HomeWeeklyRhythmPresentation.weekInputs(
            now: today,
            calendar: calendar,
            schedule: { _ in .unscheduled },
            completedSessionDates: [],
            pausedDays: []
        )
        let presentations = HomeWeeklyRhythmPresentation.days(
            inputs: inputs,
            now: today,
            calendar: calendar
        )

        #expect(presentations.count == 7)
        #expect(presentations.allSatisfy { $0.state == .rest || $0.state == .todayRest })
        #expect(presentations.contains { $0.state == .todayRest })
        #expect(presentations.filter { $0.state == .todayRest }.count == 1)
        #expect(
            HomeWeeklyRhythmPresentation.stripAccessibilityLabel(days: presentations)
                == "This week, 0 days with a completed workout"
        )
    }

    @Test func accessibilityLabels_includeWeekdayAndStatus() {
        let monday = day(2026, 12, 21)
        let label = HomeWeeklyRhythmPresentation.accessibilityLabel(
            date: monday,
            weekday: calendar.component(.weekday, from: monday),
            state: .completed,
            calendar: calendar
        )
        let weekdayName = calendar.weekdaySymbols[calendar.component(.weekday, from: monday) - 1]
        #expect(label.contains(weekdayName))
        #expect(label.contains("completed"))
        #expect(
            HomeWeeklyRhythmPresentation.accessibilityLabel(
                date: day(2026, 12, 24),
                weekday: calendar.component(.weekday, from: day(2026, 12, 24)),
                state: .todayPaused,
                calendar: calendar
            ).contains("today, paused")
        )
    }

    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? Date()
    }
}

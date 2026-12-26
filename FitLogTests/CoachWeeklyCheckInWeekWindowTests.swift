//
//  CoachWeeklyCheckInWeekWindowTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct CoachWeeklyCheckInWeekWindowTests {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    /// US iPhone default: Gregorian, week starts Sunday.
    private var usSundayStart: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.firstWeekday = 1
        return calendar
    }

    @Test func thursday_reviewsTheISOWeekThatEndedSunday() {
        let thursday = date(2026, 12, 24, 15, calendar: utc)
        let reviewed = CoachWeeklyCheckInWeekWindow.reviewedWeekContaining(
            now: thursday,
            calendar: utc
        )
        #expect(CoachWeeklyCheckInWeekWindow.weekKey(for: reviewed, calendar: utc) == "2026-W51")
        #expect(
            CoachWeeklyCheckInWeekWindow.rangeLine(weekContaining: reviewed, calendar: utc)
                == "Dec 14–20"
        )
    }

    @Test func tuesdayAndWednesday_stayOnTheClosedISOWeek() {
        let tuesday = date(2026, 12, 29, 10, calendar: utc)
        let wednesday = date(2026, 12, 30, 10, calendar: utc)
        #expect(
            CoachWeeklyCheckInWeekWindow.weekKey(
                for: CoachWeeklyCheckInWeekWindow.reviewedWeekContaining(now: tuesday, calendar: utc),
                calendar: utc
            ) == "2026-W52"
        )
        #expect(
            CoachWeeklyCheckInWeekWindow.weekKey(
                for: CoachWeeklyCheckInWeekWindow.reviewedWeekContaining(now: wednesday, calendar: utc),
                calendar: utc
            ) == "2026-W52"
        )
    }

    @Test func sundayEvening_reviewsTheISOWeekEndingToday() {
        let sunday = date(2026, 12, 27, 19, calendar: utc)
        let reviewed = CoachWeeklyCheckInWeekWindow.reviewedWeekContaining(
            now: sunday,
            calendar: utc
        )
        #expect(CoachWeeklyCheckInWeekWindow.weekKey(for: reviewed, calendar: utc) == "2026-W52")
        #expect(
            CoachWeeklyCheckInWeekWindow.rangeLine(weekContaining: reviewed, calendar: utc)
                == "Dec 21–27"
        )
    }

    @Test func usSundayStartCalendar_countsSundaySessionsInTheClosedISOWeek() {
        let thursday = date(2026, 12, 24, 15, calendar: usSundayStart)
        let bench = Exercise(
            id: UUID(),
            name: "Bench Press",
            description: "",
            targetedMuscles: [.chest],
            exerciseRole: .compound,
            movementPattern: .horizontalPush
        )
        let row = WorkoutExercise(id: UUID(), exercise: bench, recommendedSets: 3, recommendedReps: "8-12")
        let sundaySession = session(
            exercise: row,
            endedAt: date(2026, 12, 20, 18, calendar: usSundayStart)
        )
        let saturdaySession = session(
            exercise: row,
            endedAt: date(2026, 12, 19, 18, calendar: usSundayStart)
        )

        let input = CoachWeeklyCheckInSnapshotBuilder.makeInput(
            completedSessions: [saturdaySession, sundaySession],
            trainingProgram: .empty(anchorDayKey: "2026-12-24"),
            workouts: [],
            exercises: [bench],
            readinessLastWeek: [],
            readinessPriorWeekAverage: nil,
            limitations: [],
            consistencyLock: nil,
            weightUnit: .pounds,
            hasDynamicProgram: false,
            hasActiveSession: false,
            now: thursday,
            calendar: usSundayStart
        )

        #expect(input.weekKey == "2026-W51")
        #expect(input.reviewedWeekKey == "2026-W51")
        #expect(input.completedSessionsLastWeek == 2)
        #expect(input.weekKey == input.reviewedWeekKey)
    }

    @Test func usSundayStartCalendar_tuesdayStillCountsClosingSunday() {
        let tuesday = date(2026, 12, 29, 9, calendar: usSundayStart)
        let bench = Exercise(
            id: UUID(),
            name: "Bench Press",
            description: "",
            targetedMuscles: [.chest],
            exerciseRole: .compound,
            movementPattern: .horizontalPush
        )
        let row = WorkoutExercise(id: UUID(), exercise: bench)
        let closingSunday = session(
            exercise: row,
            endedAt: date(2026, 12, 27, 18, calendar: usSundayStart)
        )
        let newMonday = session(
            exercise: row,
            endedAt: date(2026, 12, 28, 18, calendar: usSundayStart)
        )

        let input = CoachWeeklyCheckInSnapshotBuilder.makeInput(
            completedSessions: [closingSunday, newMonday],
            trainingProgram: .empty(anchorDayKey: "2026-12-28"),
            workouts: [],
            exercises: [bench],
            readinessLastWeek: [],
            readinessPriorWeekAverage: nil,
            limitations: [],
            consistencyLock: nil,
            weightUnit: .pounds,
            hasDynamicProgram: false,
            hasActiveSession: false,
            now: tuesday,
            calendar: usSundayStart
        )

        #expect(input.reviewedWeekKey == "2026-W52")
        #expect(input.completedSessionsLastWeek == 1)
        #expect(input.weekKey == "2026-W52")
    }

    @Test func summary_includesReadableWeekRange() {
        let thursday = date(2026, 12, 24, 15, calendar: utc)
        var input = CoachWeeklyCheckInInput.empty(now: thursday, calendar: utc)
        input.hasScheduledPlan = true
        input.lifetimeCompletedSessions = 4
        let summary = CoachWeeklyCheckInEngine.makeSummary(input)
        #expect(summary.weekRangeLine == "Dec 14–20")
        #expect(summary.accessibilitySummary.contains("Dec 14–20"))
    }

    @Test func rangeLine_crossesMonthBoundary() {
        let weekInDecemberStart = date(2026, 11, 30, 12, calendar: utc)
        #expect(
            CoachWeeklyCheckInWeekWindow.rangeLine(
                weekContaining: weekInDecemberStart,
                calendar: utc
            ) == "Nov 30–Dec 6"
        )
    }

    private func date(
        _ year: Int,
        _ month: Int,
        _ day: Int,
        _ hour: Int,
        calendar: Calendar
    ) -> Date {
        var components = DateComponents()
        components.calendar = calendar
        components.timeZone = calendar.timeZone
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        return components.date!
    }

    private func session(exercise: WorkoutExercise, endedAt: Date) -> WorkoutSession {
        let workout = Workout(id: UUID(), name: "Push A", exercises: [exercise])
        return WorkoutSession(
            id: UUID(),
            workout: workout,
            startTime: endedAt.addingTimeInterval(-3600),
            endTime: endedAt,
            exerciseLogs: [
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: exercise,
                    loggedSets: [
                        LoggedSet(
                            id: UUID(),
                            weight: 135,
                            reps: 8,
                            restTime: 90,
                            timestamp: endedAt,
                            setType: .working
                        )
                    ]
                )
            ]
        )
    }
}

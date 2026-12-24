//
//  HomeWeeklyRhythmPresentation.swift
//  FitLog
//
//  Pure weekly-rhythm day states for the Home dot strip.
//

import Foundation

enum HomeWeeklyRhythmScheduleKind: String, Equatable, Sendable {
    case planned
    case rest
    case unscheduled
}

enum HomeWeeklyRhythmDayState: String, Equatable, Sendable, CaseIterable {
    case completed
    case planned
    case todayCompleted
    case todayPlanned
    case todayRest
    case paused
    case todayPaused
    case rest

    var isToday: Bool {
        switch self {
        case .todayCompleted, .todayPlanned, .todayRest, .todayPaused:
            return true
        case .completed, .planned, .paused, .rest:
            return false
        }
    }

    var statusPhrase: String {
        switch self {
        case .completed:
            return "completed"
        case .planned:
            return "planned"
        case .todayCompleted:
            return "today, completed"
        case .todayPlanned:
            return "today, planned"
        case .todayRest:
            return "today, rest"
        case .paused:
            return "paused"
        case .todayPaused:
            return "today, paused"
        case .rest:
            return "rest"
        }
    }
}

struct HomeWeeklyRhythmDayInput: Equatable, Sendable {
    var date: Date
    var weekday: Int
    var schedule: HomeWeeklyRhythmScheduleKind
    var hasCompletedWorkout: Bool
    var isPaused: Bool
}

struct HomeWeeklyRhythmDayPresentation: Equatable, Sendable, Identifiable {
    var date: Date
    var weekday: Int
    var state: HomeWeeklyRhythmDayState
    var weekdayLabel: String
    var accessibilityLabel: String

    var id: Date { date }
}

enum HomeWeeklyRhythmPresentation {
    static func scheduleKind(from resolved: ResolvedScheduleDay) -> HomeWeeklyRhythmScheduleKind {
        switch resolved {
        case .workout:
            return .planned
        case .rest:
            return .rest
        case .unscheduled:
            return .unscheduled
        }
    }

    static func dayState(
        isToday: Bool,
        schedule: HomeWeeklyRhythmScheduleKind,
        hasCompletedWorkout: Bool,
        isPaused: Bool
    ) -> HomeWeeklyRhythmDayState {
        if isToday {
            if hasCompletedWorkout { return .todayCompleted }
            if isPaused { return .todayPaused }
            if schedule == .planned { return .todayPlanned }
            return .todayRest
        }
        if hasCompletedWorkout { return .completed }
        if isPaused { return .paused }
        if schedule == .planned { return .planned }
        return .rest
    }

    static func days(
        inputs: [HomeWeeklyRhythmDayInput],
        now: Date,
        calendar: Calendar = .current
    ) -> [HomeWeeklyRhythmDayPresentation] {
        let today = calendar.startOfDay(for: now)
        return inputs.map { input in
            let dayStart = calendar.startOfDay(for: input.date)
            let isToday = calendar.isDate(dayStart, inSameDayAs: today)
            let state = dayState(
                isToday: isToday,
                schedule: input.schedule,
                hasCompletedWorkout: input.hasCompletedWorkout,
                isPaused: input.isPaused
            )
            return HomeWeeklyRhythmDayPresentation(
                date: dayStart,
                weekday: input.weekday,
                state: state,
                weekdayLabel: shortWeekdayLabel(weekday: input.weekday, calendar: calendar),
                accessibilityLabel: accessibilityLabel(
                    date: dayStart,
                    weekday: input.weekday,
                    state: state,
                    calendar: calendar
                )
            )
        }
    }

    static func weekInputs(
        now: Date,
        calendar: Calendar = .current,
        schedule: (Date) -> ResolvedScheduleDay,
        completedSessionDates: [Date],
        pausedDays: Set<Date>
    ) -> [HomeWeeklyRhythmDayInput] {
        let completedStarts = Set(completedSessionDates.map { calendar.startOfDay(for: $0) })
        let pausedStarts = Set(pausedDays.map { calendar.startOfDay(for: $0) })
        return TrainingProgramState.orderedCalendarDaysInWeek(containing: now, calendar: calendar).map { day in
            let start = calendar.startOfDay(for: day)
            return HomeWeeklyRhythmDayInput(
                date: start,
                weekday: calendar.component(.weekday, from: start),
                schedule: scheduleKind(from: schedule(start)),
                hasCompletedWorkout: completedStarts.contains(start),
                isPaused: pausedStarts.contains(start)
            )
        }
    }

    static func stripAccessibilityLabel(days: [HomeWeeklyRhythmDayPresentation]) -> String {
        let completed = days.filter { $0.state == .completed || $0.state == .todayCompleted }.count
        return "This week, \(completed) day\(completed == 1 ? "" : "s") with a completed workout"
    }

    static func shortWeekdayLabel(weekday: Int, calendar: Calendar = .current) -> String {
        let symbols = calendar.shortWeekdaySymbols
        guard weekday >= 1, weekday <= symbols.count else { return "—" }
        return String(symbols[weekday - 1].prefix(1)).uppercased()
    }

    static func accessibilityLabel(
        date: Date,
        weekday: Int,
        state: HomeWeeklyRhythmDayState,
        calendar: Calendar = .current
    ) -> String {
        let symbols = calendar.weekdaySymbols
        let name = (weekday >= 1 && weekday <= symbols.count) ? symbols[weekday - 1] : "Day"
        let dayNum = calendar.component(.day, from: date)
        return "\(name) \(dayNum), \(state.statusPhrase)"
    }
}

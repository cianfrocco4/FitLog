//
//  WeeklyRecapSnapshotBuilder.swift
//  FitLog
//
//  Maps already-loaded sessions, plan history, muscles, and Consistency Lock
//  into a recap input. Callers own store access.
//

import Foundation

enum WeeklyRecapSnapshotBuilder {
    static func makeInput(
        completedSessions: [WorkoutSession],
        trainingProgram: TrainingProgramState,
        exercises: [Exercise],
        consistencyLockWindows: [ConsistencyLockWindow],
        dayStreak: Int,
        weightUnit: WeightDisplayUnit,
        now: Date = Date(),
        calendar: Calendar = .current,
        weekContaining: Date? = nil,
        hasDynamicProgram: Bool = false,
        liveResolve: ((Date) -> ResolvedScheduleDay)? = nil
    ) -> WeeklyRecapInput {
        let recapDate = weekContaining ?? WeeklyRecapAvailability.recapWeekContaining(
            now: now,
            calendar: calendar
        )
        let plan = plannedHistory(
            program: trainingProgram,
            weekContaining: recapDate,
            now: now,
            calendar: calendar,
            hasDynamicProgram: hasDynamicProgram,
            liveResolve: liveResolve
        )
        var muscles: [UUID: [String]] = [:]
        for exercise in exercises {
            muscles[exercise.id] = exercise.targetedMuscles.map(\.rawValue)
        }
        return WeeklyRecapInput(
            now: now,
            calendar: calendar,
            weekContaining: recapDate,
            completedSessions: completedSessions,
            historySessions: completedSessions,
            plannedSessions: plan.count,
            plannedHistoryComplete: plan.isComplete,
            musclesByExerciseID: muscles,
            dayStreak: dayStreak,
            consistencyLockWindows: consistencyLockWindows,
            weightUnit: weightUnit
        )
    }

    static func makeRecap(
        completedSessions: [WorkoutSession],
        trainingProgram: TrainingProgramState,
        exercises: [Exercise],
        consistencyLockWindows: [ConsistencyLockWindow],
        dayStreak: Int,
        weightUnit: WeightDisplayUnit,
        now: Date = Date(),
        calendar: Calendar = .current,
        weekContaining: Date? = nil,
        hasDynamicProgram: Bool = false,
        liveResolve: ((Date) -> ResolvedScheduleDay)? = nil
    ) -> WeeklyRecap {
        WeeklyRecapEngine.recap(
            for: makeInput(
                completedSessions: completedSessions,
                trainingProgram: trainingProgram,
                exercises: exercises,
                consistencyLockWindows: consistencyLockWindows,
                dayStreak: dayStreak,
                weightUnit: weightUnit,
                now: now,
                calendar: calendar,
                weekContaining: weekContaining,
                hasDynamicProgram: hasDynamicProgram,
                liveResolve: liveResolve
            )
        )
    }

    /// Cite a planned count only when every day in the recap week has recorded
    /// Plan history (freeze or override) or a live assignment for today.
    /// Week membership uses ISO days; live resolve uses the user's calendar so
    /// Plan and dynamic-program assignments stay aligned.
    static func plannedHistory(
        program: TrainingProgramState,
        weekContaining date: Date,
        now: Date,
        calendar: Calendar,
        hasDynamicProgram: Bool = false,
        liveResolve: ((Date) -> ResolvedScheduleDay)? = nil
    ) -> (count: Int?, isComplete: Bool) {
        let hasPlan = !program.cycleEntries.isEmpty
            || !program.frozenCalendarDays.isEmpty
            || !program.dayOverrides.isEmpty
            || hasDynamicProgram
        guard hasPlan else { return (nil, false) }

        let iso = WeeklyRecapAvailability.isoCalendar(from: calendar)
        guard let interval = iso.dateInterval(of: .weekOfYear, for: date) else {
            return (nil, false)
        }

        let engine = TrainingScheduleEngine(calendar: calendar)
        let today = calendar.startOfDay(for: now)
        var count = 0
        var day = interval.start
        while day < interval.end {
            let dayStart = calendar.startOfDay(for: day)
            let key = TrainingProgramState.dayKey(for: dayStart, calendar: calendar)
            let recorded: ResolvedScheduleDay?
            if let overridden = program.resolvedPastDayOverride(dayKey: key) {
                recorded = overridden
            } else if let frozen = program.frozenCalendarDays[key] {
                recorded = frozen.asResolved()
            } else if dayStart >= today {
                recorded = liveResolve?(dayStart) ?? engine.resolve(date: dayStart, program: program)
            } else {
                recorded = nil
            }
            guard let recorded else { return (nil, false) }
            if case .workout = recorded {
                count += 1
            }
            day = iso.date(byAdding: .day, value: 1, to: day) ?? interval.end
        }
        return (count, true)
    }
}

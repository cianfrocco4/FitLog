//
//  HomeVisibleScheduleResolver.swift
//  FitLog
//
//  Home rhythm and Consistency Lock prompt need past planned days even when
//  freeze-yesterday has not snapshotted them. Frozen history still wins.
//

import Foundation

enum HomeVisibleScheduleResolver {
    static func resolve(
        date: Date,
        now: Date,
        calendar: Calendar = .current,
        program: TrainingProgramState,
        dynamicProgram: DynamicProgramState?
    ) -> ResolvedScheduleDay {
        let todayStart = calendar.startOfDay(for: now)
        let dateStart = calendar.startOfDay(for: date)
        if dateStart >= todayStart {
            return liveDay(
                date: dateStart,
                calendar: calendar,
                program: program,
                dynamicProgram: dynamicProgram
            )
        }

        let key = TrainingProgramState.dayKey(for: dateStart, calendar: calendar)
        if let overridden = program.resolvedPastDayOverride(dayKey: key) {
            return overridden
        }
        if let frozen = program.frozenCalendarDays[key] {
            return frozen.asResolved()
        }
        guard isOnOrAfterScheduleAnchor(
            date: dateStart,
            calendar: calendar,
            program: program,
            dynamicProgram: dynamicProgram
        ) else {
            return .unscheduled
        }
        return pastFallbackDay(
            date: dateStart,
            calendar: calendar,
            program: program,
            dynamicProgram: dynamicProgram
        )
    }

    static func liveDay(
        date: Date,
        calendar: Calendar = .current,
        program: TrainingProgramState,
        dynamicProgram: DynamicProgramState?
    ) -> ResolvedScheduleDay {
        let engine = TrainingScheduleEngine(calendar: calendar)
        if let overridden = engine.resolveOverriddenDay(date: date, program: program) {
            return overridden
        }
        return resolvedBaseDay(
            date: date,
            calendar: calendar,
            program: program,
            dynamicProgram: dynamicProgram
        )
    }

    /// Unfrozen past days ignore later week edits and block-shift extensions so
    /// Home does not rewrite what was planned when the day passed.
    static func pastFallbackDay(
        date: Date,
        calendar: Calendar = .current,
        program: TrainingProgramState,
        dynamicProgram: DynamicProgramState?
    ) -> ResolvedScheduleDay {
        var historicalDynamic = dynamicProgram
        historicalDynamic?.blockShiftDays = [:]
        return resolvedBaseDay(
            date: date,
            calendar: calendar,
            program: program,
            dynamicProgram: historicalDynamic
        )
    }

    private static func resolvedBaseDay(
        date: Date,
        calendar: Calendar,
        program: TrainingProgramState,
        dynamicProgram: DynamicProgramState?
    ) -> ResolvedScheduleDay {
        if let dynamicProgram {
            let periodization = PeriodizationEngine(calendar: calendar)
            switch periodization.resolvedTemplateDay(on: date, state: dynamicProgram) {
            case .rest:
                return .rest
            case .unscheduled:
                return .unscheduled
            case .training(let template), .flex(let template):
                if let workoutID = dynamicProgram.materializedTemplateWorkoutIds[template.id] {
                    return .workout(.workout(workoutID))
                }
                return .unscheduled
            }
        }
        return TrainingScheduleEngine(calendar: calendar).defaultPlan(for: date, program: program)
    }

    static func isOnOrAfterScheduleAnchor(
        date: Date,
        calendar: Calendar,
        program: TrainingProgramState,
        dynamicProgram: DynamicProgramState?
    ) -> Bool {
        let day = calendar.startOfDay(for: date)
        if let dynamicProgram {
            return day >= calendar.startOfDay(for: dynamicProgram.anchorDate)
        }
        guard !program.cycleEntries.isEmpty,
              let anchor = TrainingProgramState.date(fromDayKey: program.anchorDayKey, calendar: calendar)
        else {
            return false
        }
        return day >= calendar.startOfDay(for: anchor)
    }
}

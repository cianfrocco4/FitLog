//
//  CoachWeeklyCheckInSnapshotBuilder.swift
//  FitLog
//
//  Maps completed sessions, plan, readiness, limitations, and Consistency Lock
//  into a primitive weekly check-in input. Callers supply already-loaded values.
//

import Foundation

enum CoachWeeklyCheckInSnapshotBuilder {
    static func makeInput(
        completedSessions: [WorkoutSession],
        trainingProgram: TrainingProgramState,
        workouts: [Workout],
        exercises: [Exercise],
        readinessLastWeek: [CoachWeeklyCheckInReadinessPoint],
        readinessPriorWeekAverage: Double?,
        limitations: [TrainingLimitation],
        consistencyLock: ConsistencyLockWindow?,
        weightUnit: WeightDisplayUnit,
        hasDynamicProgram: Bool,
        hasActiveSession: Bool,
        planDays: [CoachWeeklyCheckInPlanDay] = [],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> CoachWeeklyCheckInInput {
        let completed = completedSessions.filter(\.isCompleted)
        let lastWeekDate = CoachWeeklyCheckInWeekWindow.reviewedWeekContaining(
            now: now,
            calendar: calendar
        )
        let priorWeekDate = CoachWeeklyCheckInWeekWindow.priorWeekContaining(
            now: now,
            calendar: calendar
        )
        let reviewedWeekKey = CoachWeeklyCheckInWeekWindow.weekKey(
            for: lastWeekDate,
            calendar: calendar
        )
        // Settle dismiss/apply on the reviewed ISO week so Sunday and Monday
        // of the same recap do not show the card twice.
        let weekKey = reviewedWeekKey

        let lastWeekSessions = sessions(completed, inWeekContaining: lastWeekDate, calendar: calendar)
        let priorWeekSessions = sessions(completed, inWeekContaining: priorWeekDate, calendar: calendar)
        let thisWeekSessions = sessions(completed, inWeekContaining: now, calendar: calendar)

        let hasScheduledPlan = !trainingProgram.cycleEntries.isEmpty || hasDynamicProgram
        let plannedHistoryComplete = lastWeekPlanIsComplete(
            planDays: planDays,
            weekContaining: lastWeekDate,
            calendar: calendar
        )
        let plannedLastWeek = plannedHistoryComplete
            ? plannedSessionCount(
                program: trainingProgram,
                weekContaining: lastWeekDate,
                now: now,
                calendar: calendar,
                planDays: planDays
            )
            : 0
        let lastSessionDate = completed.compactMap { $0.endTime ?? $0.startTime }.max()
        let recentCutoff = calendar.date(byAdding: .day, value: -14, to: calendar.startOfDay(for: now)) ?? now
        let hasRecentTrainingActivity = !lastWeekSessions.isEmpty
            || !thisWeekSessions.isEmpty
            || (lastSessionDate.map { $0 >= recentCutoff } ?? false)

        let pr = personalRecords(in: lastWeekSessions, history: completed, weightUnit: weightUnit)
        let upcomingDays = upcomingTrainingDays(
            program: trainingProgram,
            workouts: workouts,
            now: now,
            calendar: calendar,
            planDays: planDays,
            hasDynamicProgram: hasDynamicProgram
        )
        let nextDay = upcomingDays.first
        let overlap = limitationOverlap(
            nextDay: nextDay,
            exercises: exercises,
            limitations: limitations
        )

        return CoachWeeklyCheckInInput(
            now: now,
            calendar: calendar,
            weekKey: weekKey,
            reviewedWeekKey: reviewedWeekKey,
            completedSessionsLastWeek: lastWeekSessions.count,
            plannedSessionsLastWeek: plannedLastWeek,
            plannedSessionsLastWeekIsComplete: plannedHistoryComplete,
            completedSessionsPriorWeek: priorWeekSessions.count,
            lifetimeCompletedSessions: completed.count,
            prCountLastWeek: pr.count,
            prHighlight: pr.highlight,
            volumeLastWeekLbRep: volume(lastWeekSessions),
            volumePriorWeekLbRep: volume(priorWeekSessions),
            readinessLastWeek: readinessLastWeek,
            readinessPriorWeekAverage: readinessPriorWeekAverage,
            limitationSummary: {
                let pill = LimitationSummaryFormatter.pillText(limitations)
                return pill.isEmpty ? nil : pill
            }(),
            limitationOverlap: overlap,
            consistencyLockActive: consistencyLock?.isActive == true,
            consistencyLockReasonTitle: consistencyLock?.reason.displayTitle,
            hasScheduledPlan: hasScheduledPlan,
            hasRecentTrainingActivity: hasRecentTrainingActivity,
            progressionCandidate: progressionCandidate(
                lastWeekSessions: lastWeekSessions,
                exercises: exercises,
                limitations: limitations,
                upcomingDays: upcomingDays
            ),
            nextTrainingDayIndex: nextDay?.dayIndex,
            nextTrainingDayKey: nextDay?.dayKey,
            nextTrainingDayName: nextDay?.dayName,
            nextTrainingFocus: nextDay?.focus,
            weightUnit: weightUnit,
            hasActiveProgram: hasScheduledPlan,
            hasActiveSession: hasActiveSession
        )
    }

    // MARK: - Week windows

    static func sessions(
        _ sessions: [WorkoutSession],
        inWeekContaining date: Date,
        calendar: Calendar
    ) -> [WorkoutSession] {
        guard let interval = CoachWeeklyCheckInWeekWindow.interval(
            containing: date,
            calendar: calendar
        ) else { return [] }
        return sessions.filter { session in
            guard let end = session.endTime else { return false }
            return end >= interval.start && end < interval.end
        }
    }

    static func plannedSessionCount(
        program: TrainingProgramState,
        weekContaining date: Date,
        now: Date,
        calendar: Calendar,
        planDays: [CoachWeeklyCheckInPlanDay] = []
    ) -> Int {
        let iso = CoachWeeklyCheckInWeekWindow.isoCalendar(from: calendar)
        guard let interval = CoachWeeklyCheckInWeekWindow.interval(
            containing: date,
            calendar: calendar
        ) else { return 0 }
        if !planDays.isEmpty {
            return planDays.filter { day in
                day.date >= interval.start
                    && day.date < interval.end
                    && day.hasRecordedAssignment
                    && day.libraryWorkoutId != nil
            }.count
        }
        guard !program.cycleEntries.isEmpty else { return 0 }
        let engine = TrainingScheduleEngine(calendar: calendar)
        let today = calendar.startOfDay(for: now)
        var count = 0
        var day = interval.start
        while day < interval.end {
            switch resolvedDay(day, program: program, today: today, engine: engine, calendar: calendar) {
            case .workout:
                count += 1
            case .rest, .unscheduled:
                break
            }
            day = iso.date(byAdding: .day, value: 1, to: day) ?? interval.end
        }
        return count
    }

    static func lastWeekPlanIsComplete(
        planDays: [CoachWeeklyCheckInPlanDay],
        weekContaining date: Date,
        calendar: Calendar
    ) -> Bool {
        if planDays.isEmpty { return true }
        guard let interval = CoachWeeklyCheckInWeekWindow.interval(
            containing: date,
            calendar: calendar
        ) else { return false }
        let lastWeekDays = planDays.filter { $0.date >= interval.start && $0.date < interval.end }
        return lastWeekDays.count >= 7 && lastWeekDays.allSatisfy(\.hasRecordedAssignment)
    }

    // MARK: - Metrics

    static func volume(_ sessions: [WorkoutSession]) -> Double {
        sessions.reduce(0) { partial, session in
            partial + session.exerciseLogs.flatMap(\.loggedSets).reduce(0) { $0 + $1.totalVolumeLoad }
        }
    }

    static func personalRecords(
        in weekSessions: [WorkoutSession],
        history: [WorkoutSession],
        weightUnit: WeightDisplayUnit
    ) -> (count: Int, highlight: String?) {
        let weekIds = Set(weekSessions.map(\.id))
        let ordered = history.sorted { ($0.endTime ?? $0.startTime) < ($1.endTime ?? $1.startTime) }
        var maxWeight: [UUID: Double] = [:]
        var count = 0
        var highlight: String?

        for session in ordered {
            let inWeek = weekIds.contains(session.id)
            for log in session.exerciseLogs {
                guard let exerciseId = log.workoutExercise.exerciseId else { continue }
                let working = log.loggedSets.filter(\.countsTowardLoadPRMetrics)
                guard let top = working.map(\.weight).max(), top > 0 else { continue }
                let previous = maxWeight[exerciseId] ?? 0
                if previous > 0, top > previous + 0.01, inWeek {
                    count += 1
                    if highlight == nil {
                        let name = log.workoutExercise.snapshot?.nameAtTimeOfLog ?? "a lift"
                        highlight = "\(name) \(CoachActionPOSIX.formatWeight(storedPounds: top, unit: weightUnit))"
                    }
                }
                maxWeight[exerciseId] = max(previous, top)
            }
        }
        return (count, highlight)
    }

    // MARK: - Plan / limitations / progression

    private struct NextTrainingDay {
        var dayIndex: Int
        var dayKey: String
        var dayName: String
        var focus: String
        var exercises: [CoachWeeklyCheckInScheduledExercise]
    }

    private static func upcomingTrainingDays(
        program: TrainingProgramState,
        workouts: [Workout],
        now: Date,
        calendar: Calendar,
        planDays: [CoachWeeklyCheckInPlanDay],
        hasDynamicProgram: Bool
    ) -> [NextTrainingDay] {
        let workoutsById = Dictionary(workouts.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        let today = calendar.startOfDay(for: now)
        guard let weekInterval = calendar.dateInterval(of: .weekOfYear, for: now) else { return [] }
        var days: [NextTrainingDay] = []

        if !planDays.isEmpty || hasDynamicProgram {
            let upcoming = planDays
                .filter { calendar.startOfDay(for: $0.date) >= today && $0.date < weekInterval.end }
                .sorted { $0.date < $1.date }
            for day in upcoming {
                guard let workoutId = day.libraryWorkoutId else { continue }
                days.append(
                    makeNextDay(
                        date: day.date,
                        workout: workoutsById[workoutId],
                        calendar: calendar
                    )
                )
            }
            return days
        }

        guard !program.cycleEntries.isEmpty else { return [] }
        let engine = TrainingScheduleEngine(calendar: calendar)
        var date = today
        while date < weekInterval.end {
            defer { date = calendar.date(byAdding: .day, value: 1, to: date) ?? weekInterval.end }
            guard case .workout(let ref) = engine.resolve(date: date, program: program) else { continue }
            days.append(
                makeNextDay(
                    date: date,
                    workout: workoutsById[ref.libraryWorkoutId],
                    calendar: calendar
                )
            )
        }
        return days
    }

    private static func makeNextDay(
        date: Date,
        workout: Workout?,
        calendar: Calendar
    ) -> NextTrainingDay {
        let dayIndex = calendar.component(.weekday, from: date) - 1
        let dayKey = TrainingProgramState.dayKey(for: date, calendar: calendar)
        let scheduled = (workout?.exercises ?? []).compactMap { row -> CoachWeeklyCheckInScheduledExercise? in
            guard let exerciseId = row.exerciseId else { return nil }
            let name = row.snapshot?.nameAtTimeOfLog ?? workout?.name ?? "Exercise"
            return CoachWeeklyCheckInScheduledExercise(
                exerciseId: exerciseId,
                exerciseName: name,
                sets: max(1, row.recommendedSets),
                reps: row.recommendedReps,
                dayIndex: dayIndex,
                dayKey: dayKey,
                dayName: shortWeekdayName(dayIndex)
            )
        }
        return NextTrainingDay(
            dayIndex: dayIndex,
            dayKey: dayKey,
            dayName: shortWeekdayName(dayIndex),
            focus: workout?.name ?? "Training",
            exercises: scheduled
        )
    }

    private static func limitationOverlap(
        nextDay: NextTrainingDay?,
        exercises: [Exercise],
        limitations: [TrainingLimitation]
    ) -> CoachWeeklyCheckInLimitationOverlap? {
        guard let nextDay, !limitations.isEmpty else { return nil }
        let catalog = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        for scheduled in nextDay.exercises {
            guard let exercise = catalog[scheduled.exerciseId] else { continue }
            let match = LimitationExerciseMatcher.match(
                exercise: exercise,
                displayName: scheduled.exerciseName,
                limitations: limitations
            )
            switch match {
            case .none:
                continue
            case .avoid(let regions):
                let swap = bestSwap(
                    from: exercise,
                    catalog: exercises,
                    limitations: limitations
                )
                return CoachWeeklyCheckInLimitationOverlap(
                    scheduled: scheduled,
                    mode: .avoid,
                    regionTitle: LimitationCopy.joinedRegionTitles(regions),
                    swapToExerciseId: swap?.id,
                    swapToExerciseName: swap?.name
                )
            case .modifyCapLoad(let regions):
                return CoachWeeklyCheckInLimitationOverlap(
                    scheduled: scheduled,
                    mode: .modifyCapLoad,
                    regionTitle: LimitationCopy.joinedRegionTitles(regions),
                    swapToExerciseId: nil,
                    swapToExerciseName: nil
                )
            }
        }
        return nil
    }

    private static func bestSwap(
        from baseline: Exercise,
        catalog: [Exercise],
        limitations: [TrainingLimitation]
    ) -> Exercise? {
        let ranked = catalog
            .filter { $0.id != baseline.id && $0.modality != .cardio }
            .map { candidate in
                (candidate, ExerciseSwapSimilarity.score(candidate: candidate, baseline: baseline, slotMuscleMatch: false))
            }
            .sorted { lhs, rhs in
                if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
                return lhs.0.name < rhs.0.name
            }
        let partitioned = LimitationSwapRanker.partition(
            candidates: ranked,
            limitations: limitations,
            searchActive: false
        )
        return partitioned.recommended.first?.exercise
    }

    private static func progressionCandidate(
        lastWeekSessions: [WorkoutSession],
        exercises: [Exercise],
        limitations: [TrainingLimitation],
        upcomingDays: [NextTrainingDay]
    ) -> CoachWeeklyCheckInProgressionCandidate? {
        let catalog = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        let ordered = lastWeekSessions.sorted { ($0.endTime ?? $0.startTime) > ($1.endTime ?? $1.startTime) }
        for session in ordered {
            for log in session.exerciseLogs {
                guard let exerciseId = log.workoutExercise.exerciseId else { continue }
                if let exercise = catalog[exerciseId] {
                    let match = LimitationExerciseMatcher.match(
                        exercise: exercise,
                        displayName: log.workoutExercise.snapshot?.nameAtTimeOfLog,
                        limitations: limitations
                    )
                    if case .avoid = match { continue }
                    if case .modifyCapLoad = match { continue }
                }
                let working = log.loggedSets.filter(\.countsTowardLoadPRMetrics)
                guard working.count >= max(1, log.workoutExercise.recommendedSets) else { continue }
                guard let topWeight = working.map(\.weight).max(), topWeight > 0 else { continue }
                let topSets = working.filter { abs($0.weight - topWeight) < 0.01 }
                let minReps = topSets.map(\.reps).min() ?? 0
                let range = parseRepRange(log.workoutExercise.recommendedReps)
                guard minReps >= range.upper else { continue }
                let proposed = min(50, max(range.upper + 1, minReps + 1))
                let name = log.workoutExercise.snapshot?.nameAtTimeOfLog
                    ?? catalog[exerciseId]?.name
                    ?? "this lift"
                guard let scheduled = upcomingDays
                    .flatMap(\.exercises)
                    .first(where: { $0.exerciseId == exerciseId })
                else { continue }
                return CoachWeeklyCheckInProgressionCandidate(
                    exerciseId: exerciseId,
                    exerciseName: name,
                    currentWeightLb: topWeight,
                    currentSets: scheduled.sets,
                    currentReps: scheduled.reps,
                    proposedReps: proposed,
                    dayKey: scheduled.dayKey,
                    dayIndex: scheduled.dayIndex
                )
            }
        }
        return nil
    }

    private static func resolvedDay(
        _ date: Date,
        program: TrainingProgramState,
        today: Date,
        engine: TrainingScheduleEngine,
        calendar: Calendar
    ) -> ResolvedScheduleDay {
        let dayStart = calendar.startOfDay(for: date)
        if dayStart < today {
            let key = TrainingProgramState.dayKey(for: date, calendar: calendar)
            if let overridden = program.resolvedPastDayOverride(dayKey: key) {
                return overridden
            }
            if let frozen = program.frozenCalendarDays[key] {
                return frozen.asResolved()
            }
        }
        return engine.resolve(date: date, program: program)
    }

    private static func parseRepRange(_ raw: String) -> (lower: Int, upper: Int) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(whereSeparator: { $0 == "-" || $0 == "–" })
        if parts.count == 2, let lower = Int(parts[0]), let upper = Int(parts[1]), lower > 0, upper >= lower {
            return (lower, upper)
        }
        if let value = Int(trimmed), value > 0 {
            return (value, value)
        }
        return (8, 12)
    }

    private static func shortWeekdayName(_ dayIndex: Int) -> String {
        let names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        guard names.indices.contains(dayIndex) else { return "Day" }
        return names[dayIndex]
    }
}

//
//  MissedDayRescheduleEngine.swift
//  FitLog
//
//  Pure missed-day detection and one-tap reschedule proposals.
//  Uses TrainingScheduleEngine + dayOverrides conventions. No persistence.
//

import Foundation

enum MissedDayRescheduleEngine {
    // MARK: - Resolve

    /// Overrides win. Past days then use the frozen Plan snapshot, matching
    /// `DataManager.resolvedScheduleDay`; unfrozen past days stay unscheduled
    /// instead of inventing a live-rotation assignment.
    static func resolve(
        date: Date,
        program: TrainingProgramState,
        now: Date,
        calendar: Calendar
    ) -> ResolvedScheduleDay {
        let engine = TrainingScheduleEngine(calendar: calendar)
        if let overridden = engine.resolveOverriddenDay(date: date, program: program) {
            return overridden
        }
        let dayStart = calendar.startOfDay(for: date)
        let todayStart = calendar.startOfDay(for: now)
        if dayStart < todayStart {
            let key = TrainingProgramState.dayKey(for: date, calendar: calendar)
            if let frozen = program.frozenCalendarDays[key] {
                return frozen.asResolved()
            }
            return .unscheduled
        }
        return engine.resolve(date: date, program: program)
    }

    static func scheduleItem(
        for resolved: ResolvedScheduleDay,
        workoutsById: [UUID: Workout]
    ) -> MissedDayScheduleItem {
        switch resolved {
        case .rest:
            return .rest
        case .unscheduled:
            return .unscheduled
        case .workout(let ref):
            let name = workoutsById[ref.libraryWorkoutId]?.name ?? "Workout"
            return .workout(planRef: ref, name: name)
        }
    }

    // MARK: - Detection

    static func missedDays(
        program: TrainingProgramState,
        completedSessions: [WorkoutSession],
        workoutsById: [UUID: Workout],
        now: Date,
        calendar: Calendar
    ) -> [MissedTrainingDay] {
        let todayStart = calendar.startOfDay(for: now)
        let weekDays = TrainingProgramState.orderedCalendarDaysInWeek(containing: now, calendar: calendar)
        var missed: [MissedTrainingDay] = []

        for day in weekDays {
            let dayStart = calendar.startOfDay(for: day)
            guard dayStart < todayStart else { continue }
            let resolved = resolve(date: dayStart, program: program, now: now, calendar: calendar)
            guard case .workout(let ref) = resolved else { continue }
            if hasCompletedWorkout(on: dayStart, sessions: completedSessions, calendar: calendar) {
                continue
            }
            let name = workoutsById[ref.libraryWorkoutId]?.name ?? "Workout"
            missed.append(
                MissedTrainingDay(
                    dayKey: TrainingProgramState.dayKey(for: dayStart, calendar: calendar),
                    date: dayStart,
                    planRef: ref,
                    workoutName: name
                )
            )
        }
        return missed
    }

    // MARK: - Proposals

    static func proposals(
        program: TrainingProgramState,
        completedSessions: [WorkoutSession],
        workoutsById: [UUID: Workout],
        exercisesById: [UUID: Exercise],
        now: Date,
        calendar: Calendar
    ) -> [MissedDayRescheduleProposal] {
        let missed = missedDays(
            program: program,
            completedSessions: completedSessions,
            workoutsById: workoutsById,
            now: now,
            calendar: calendar
        )
        guard !missed.isEmpty else { return [] }

        var results: [MissedDayRescheduleProposal] = []
        if let shift = shiftProposal(
            missed: missed,
            program: program,
            completedSessions: completedSessions,
            workoutsById: workoutsById,
            exercisesById: exercisesById,
            now: now,
            calendar: calendar
        ) {
            results.append(shift)
        }
        if let swap = swapProposal(
            missed: missed,
            program: program,
            completedSessions: completedSessions,
            workoutsById: workoutsById,
            exercisesById: exercisesById,
            now: now,
            calendar: calendar
        ) {
            results.append(swap)
        }
        if let push = pushForwardProposal(
            missed: missed,
            program: program,
            completedSessions: completedSessions,
            workoutsById: workoutsById,
            exercisesById: exercisesById,
            now: now,
            calendar: calendar
        ) {
            results.append(push)
        }
        if results.isEmpty {
            results.append(
                noOpProposal(
                    missed: missed,
                    summary: "This week has no open day left to move the missed session onto."
                )
            )
        }
        return results
    }

    static func recommendedProposal(
        program: TrainingProgramState,
        completedSessions: [WorkoutSession],
        workoutsById: [UUID: Workout],
        exercisesById: [UUID: Exercise],
        now: Date,
        calendar: Calendar
    ) -> MissedDayRescheduleProposal? {
        proposals(
            program: program,
            completedSessions: completedSessions,
            workoutsById: workoutsById,
            exercisesById: exercisesById,
            now: now,
            calendar: calendar
        ).first
    }

    // MARK: - Apply / undo

    static func apply(
        proposal: MissedDayRescheduleProposal,
        to dayOverrides: [String: ScheduleDayOverride]
    ) -> MissedDayRescheduleApplyResult {
        let touched = proposal.overridePatch.keys.sorted()
        var prior: [String: ScheduleDayOverride] = [:]
        for key in touched {
            if let existing = dayOverrides[key] {
                prior[key] = existing
            }
        }

        var next = dayOverrides
        for key in touched {
            if let wrapped = proposal.overridePatch[key] {
                if let override = wrapped {
                    next[key] = override
                } else {
                    next.removeValue(forKey: key)
                }
            }
        }

        return MissedDayRescheduleApplyResult(
            dayOverrides: next,
            undoToken: MissedDayRescheduleUndoToken(
                priorOverridesByDayKey: prior,
                touchedDayKeys: touched
            )
        )
    }

    static func undo(
        token: MissedDayRescheduleUndoToken,
        dayOverrides: [String: ScheduleDayOverride]
    ) -> [String: ScheduleDayOverride] {
        var next = dayOverrides
        for key in token.touchedDayKeys {
            if let prior = token.priorOverridesByDayKey[key] {
                next[key] = prior
            } else {
                next.removeValue(forKey: key)
            }
        }
        return next
    }

    /// Thin wiring onto `TrainingProgramState.dayOverrides` without persistence.
    static func applying(
        proposal: MissedDayRescheduleProposal,
        to program: TrainingProgramState
    ) -> (program: TrainingProgramState, undoToken: MissedDayRescheduleUndoToken) {
        let result = apply(proposal: proposal, to: program.dayOverrides)
        var next = program
        next.dayOverrides = result.dayOverrides
        return (next, result.undoToken)
    }

    static func undoing(
        token: MissedDayRescheduleUndoToken,
        program: TrainingProgramState
    ) -> TrainingProgramState {
        var next = program
        next.dayOverrides = undo(token: token, dayOverrides: program.dayOverrides)
        return next
    }

    // MARK: - Proposal builders

    private static func shiftProposal(
        missed: [MissedTrainingDay],
        program: TrainingProgramState,
        completedSessions: [WorkoutSession],
        workoutsById: [UUID: Workout],
        exercisesById: [UUID: Exercise],
        now: Date,
        calendar: Calendar
    ) -> MissedDayRescheduleProposal? {
        var working = program
        var patch: [String: ScheduleDayOverride?] = [:]
        var moved: [MissedTrainingDay] = []

        for miss in missed {
            let openDays = openDaysInWeek(
                program: working,
                completedSessions: completedSessions,
                now: now,
                calendar: calendar
            )
            let remainingMisses = missed.filter { candidate in
                !moved.contains { $0.dayKey == candidate.dayKey }
            }
            let vacating = remainingMisses.prefix(openDays.count)
            let ignoring = Set(vacating.map(\.dayKey))
            guard let destination = bestOpenDay(
                for: miss,
                openDays: openDays,
                program: working,
                completedSessions: completedSessions,
                workoutsById: workoutsById,
                exercisesById: exercisesById,
                ignoringDayKeys: ignoring,
                now: now,
                calendar: calendar
            ) else {
                continue
            }

            let missOverride = ScheduleDayOverride(intent: .rest)
            let destOverride = ScheduleDayOverride(intent: .workout, planRef: miss.planRef)
            working.dayOverrides[miss.dayKey] = missOverride
            let destKey = TrainingProgramState.dayKey(for: destination, calendar: calendar)
            working.dayOverrides[destKey] = destOverride
            patch[miss.dayKey] = missOverride
            patch[destKey] = destOverride
            moved.append(miss)
        }

        guard !moved.isEmpty else { return nil }
        return makeProposal(
            kind: .shiftToOpenDay,
            missed: moved,
            patch: patch,
            original: program,
            updated: working,
            completedSessions: completedSessions,
            workoutsById: workoutsById,
            exercisesById: exercisesById,
            now: now,
            calendar: calendar,
            summary: moved.count == missed.count
                ? "Move missed sessions onto open days this week."
                : "Move as many missed sessions as open days allow this week."
        )
    }

    private static func swapProposal(
        missed: [MissedTrainingDay],
        program: TrainingProgramState,
        completedSessions: [WorkoutSession],
        workoutsById: [UUID: Workout],
        exercisesById: [UUID: Exercise],
        now: Date,
        calendar: Calendar
    ) -> MissedDayRescheduleProposal? {
        guard !missed.isEmpty else { return nil }
        let todayStart = calendar.startOfDay(for: now)
        let weekDays = TrainingProgramState.orderedCalendarDaysInWeek(containing: now, calendar: calendar)
        var futureTraining = weekDays.filter { day in
            let start = calendar.startOfDay(for: day)
            guard start >= todayStart else { return false }
            guard !hasCompletedWorkout(on: start, sessions: completedSessions, calendar: calendar) else {
                return false
            }
            if case .workout = resolve(date: start, program: program, now: now, calendar: calendar) {
                return true
            }
            return false
        }
        guard futureTraining.count >= missed.count else { return nil }

        var working = program
        var patch: [String: ScheduleDayOverride?] = [:]
        let ignored = Set(missed.map(\.dayKey))

        for miss in missed {
            let missedWorkout = workoutsById[miss.planRef.libraryWorkoutId]
            let ranked = futureTraining.sorted { lhs, rhs in
                let leftScore = swapScore(
                    miss: miss,
                    destination: lhs,
                    missedWorkout: missedWorkout,
                    program: working,
                    completedSessions: completedSessions,
                    workoutsById: workoutsById,
                    exercisesById: exercisesById,
                    ignoringDayKeys: ignored,
                    now: now,
                    calendar: calendar
                )
                let rightScore = swapScore(
                    miss: miss,
                    destination: rhs,
                    missedWorkout: missedWorkout,
                    program: working,
                    completedSessions: completedSessions,
                    workoutsById: workoutsById,
                    exercisesById: exercisesById,
                    ignoringDayKeys: ignored,
                    now: now,
                    calendar: calendar
                )
                if leftScore != rightScore { return leftScore > rightScore }
                return lhs > rhs
            }
            guard let destination = ranked.first else { return nil }
            futureTraining.removeAll { calendar.isDate($0, inSameDayAs: destination) }

            let destKey = TrainingProgramState.dayKey(for: destination, calendar: calendar)
            let missOverride = ScheduleDayOverride(intent: .rest)
            let destOverride = ScheduleDayOverride(intent: .workout, planRef: miss.planRef)
            working.dayOverrides[miss.dayKey] = missOverride
            working.dayOverrides[destKey] = destOverride
            patch[miss.dayKey] = missOverride
            patch[destKey] = destOverride
        }

        return makeProposal(
            kind: .swapWithFresherDay,
            missed: missed,
            patch: patch,
            original: program,
            updated: working,
            completedSessions: completedSessions,
            workoutsById: workoutsById,
            exercisesById: exercisesById,
            now: now,
            calendar: calendar,
            summary: "Move missed sessions onto later training days this week."
        )
    }

    private static func pushForwardProposal(
        missed: [MissedTrainingDay],
        program: TrainingProgramState,
        completedSessions: [WorkoutSession],
        workoutsById: [UUID: Workout],
        exercisesById: [UUID: Exercise],
        now: Date,
        calendar: Calendar
    ) -> MissedDayRescheduleProposal? {
        let todayStart = calendar.startOfDay(for: now)
        let weekDays = TrainingProgramState.orderedCalendarDaysInWeek(containing: now, calendar: calendar)
            .map { calendar.startOfDay(for: $0) }
        guard !missed.isEmpty else { return nil }

        var remainingWorkouts: [WorkoutPlanRef] = missed.map(\.planRef)
        for day in weekDays where day >= todayStart {
            if hasCompletedWorkout(on: day, sessions: completedSessions, calendar: calendar) {
                continue
            }
            if case .workout(let ref) = resolve(date: day, program: program, now: now, calendar: calendar) {
                remainingWorkouts.append(ref)
            }
        }

        let slots = weekDays.filter { day in
            day >= todayStart && !hasCompletedWorkout(on: day, sessions: completedSessions, calendar: calendar)
        }
        guard slots.count >= remainingWorkouts.count, !remainingWorkouts.isEmpty else { return nil }

        var working = program
        var patch: [String: ScheduleDayOverride?] = [:]
        for miss in missed {
            let rest = ScheduleDayOverride(intent: .rest)
            working.dayOverrides[miss.dayKey] = rest
            patch[miss.dayKey] = rest
        }

        var workoutIndex = 0
        for slot in slots {
            let key = TrainingProgramState.dayKey(for: slot, calendar: calendar)
            if workoutIndex < remainingWorkouts.count {
                let override = ScheduleDayOverride(intent: .workout, planRef: remainingWorkouts[workoutIndex])
                working.dayOverrides[key] = override
                patch[key] = override
                workoutIndex += 1
            } else {
                let rest = ScheduleDayOverride(intent: .rest)
                working.dayOverrides[key] = rest
                patch[key] = rest
            }
        }

        guard workoutIndex == remainingWorkouts.count else { return nil }
        return makeProposal(
            kind: .pushForward,
            missed: missed,
            patch: patch,
            original: program,
            updated: working,
            completedSessions: completedSessions,
            workoutsById: workoutsById,
            exercisesById: exercisesById,
            now: now,
            calendar: calendar,
            summary: "Push remaining sessions forward onto later days this week."
        )
    }

    private static func noOpProposal(
        missed: [MissedTrainingDay],
        summary: String
    ) -> MissedDayRescheduleProposal {
        MissedDayRescheduleProposal(
            id: "noop-\(missed.map(\.dayKey).joined(separator: "-"))",
            kind: .noOp,
            missedDays: missed,
            diffs: [],
            summary: summary,
            overridePatch: [:]
        )
    }

    // MARK: - Diffs

    private static func makeProposal(
        kind: MissedDayRescheduleKind,
        missed: [MissedTrainingDay],
        patch: [String: ScheduleDayOverride?],
        original: TrainingProgramState,
        updated: TrainingProgramState,
        completedSessions: [WorkoutSession],
        workoutsById: [UUID: Workout],
        exercisesById: [UUID: Exercise],
        now: Date,
        calendar: Calendar,
        summary: String
    ) -> MissedDayRescheduleProposal {
        let weekDays = TrainingProgramState.orderedCalendarDaysInWeek(containing: now, calendar: calendar)
        var diffs: [MissedDayRescheduleDayDiff] = []
        for day in weekDays {
            let start = calendar.startOfDay(for: day)
            let key = TrainingProgramState.dayKey(for: start, calendar: calendar)
            let beforeResolved = resolve(date: start, program: original, now: now, calendar: calendar)
            let afterResolved = resolve(date: start, program: updated, now: now, calendar: calendar)
            let before = scheduleItem(for: beforeResolved, workoutsById: workoutsById)
            let after = scheduleItem(for: afterResolved, workoutsById: workoutsById)
            guard before != after else { continue }

            let ignoredNeighbors = Set(missed.map(\.dayKey))
            let beforeWarning = recoveryWarning(
                item: before,
                date: start,
                sessions: completedSessions,
                workoutsById: workoutsById,
                exercisesById: exercisesById,
                programWorkouts: original,
                ignoringDayKeys: ignoredNeighbors,
                now: now,
                calendar: calendar
            )
            let afterWarning = recoveryWarning(
                item: after,
                date: start,
                sessions: completedSessions,
                workoutsById: workoutsById,
                exercisesById: exercisesById,
                programWorkouts: updated,
                ignoringDayKeys: ignoredNeighbors,
                now: now,
                calendar: calendar
            )
            diffs.append(
                MissedDayRescheduleDayDiff(
                    dayKey: key,
                    date: start,
                    before: before,
                    after: after,
                    summary: "\(weekdayLabel(start, calendar: calendar)): \(before.displayName) → \(after.displayName)",
                    recoveryWarningIntroduced: !beforeWarning && afterWarning,
                    recoveryWarningResolved: beforeWarning && !afterWarning
                )
            )
        }

        let id = "\(kind.rawValue)-\(missed.map(\.dayKey).joined(separator: "-"))"
        return MissedDayRescheduleProposal(
            id: id,
            kind: kind,
            missedDays: missed,
            diffs: diffs,
            summary: diffs.isEmpty ? summary : diffs.map(\.summary).joined(separator: "; "),
            overridePatch: patch
        )
    }

    private static func recoveryWarning(
        item: MissedDayScheduleItem,
        date: Date,
        sessions: [WorkoutSession],
        workoutsById: [UUID: Workout],
        exercisesById: [UUID: Exercise],
        programWorkouts: TrainingProgramState,
        ignoringDayKeys: Set<String>,
        now: Date,
        calendar: Calendar
    ) -> Bool {
        guard case .workout(let ref, _) = item,
              let workout = workoutsById[ref.libraryWorkoutId]
        else { return false }
        let report = MuscleRecoveryGuardrailEngine.evaluate(
            workout: workout,
            targetDate: date,
            sessions: sessions,
            exercisesById: exercisesById,
            candidateWorkouts: Array(workoutsById.values),
            now: now,
            calendar: calendar
        )
        if report.hasRecoveryWarning { return true }

        let roles = MuscleRecoveryGuardrailEngine.muscleRoles(for: workout, exercisesById: exercisesById)
        for offset in [-1, 1] {
            guard let neighbor = calendar.date(byAdding: .day, value: offset, to: date) else { continue }
            let neighborKey = TrainingProgramState.dayKey(for: neighbor, calendar: calendar)
            if ignoringDayKeys.contains(neighborKey),
               !hasCompletedWorkout(on: neighbor, sessions: sessions, calendar: calendar) {
                continue
            }
            let neighborMuscles = primaryMuscles(
                on: neighbor,
                program: programWorkouts,
                completedSessions: sessions,
                workoutsById: workoutsById,
                exercisesById: exercisesById,
                now: now,
                calendar: calendar
            )
            if !roles.primary.isDisjoint(with: neighborMuscles) {
                return true
            }
        }
        return false
    }

    // MARK: - Day picking

    private static func openDaysInWeek(
        program: TrainingProgramState,
        completedSessions: [WorkoutSession],
        now: Date,
        calendar: Calendar
    ) -> [Date] {
        let todayStart = calendar.startOfDay(for: now)
        return TrainingProgramState.orderedCalendarDaysInWeek(containing: now, calendar: calendar)
            .map { calendar.startOfDay(for: $0) }
            .filter { day in
                guard day >= todayStart else { return false }
                guard !hasCompletedWorkout(on: day, sessions: completedSessions, calendar: calendar) else {
                    return false
                }
                switch resolve(date: day, program: program, now: now, calendar: calendar) {
                case .rest, .unscheduled:
                    return true
                case .workout:
                    return false
                }
            }
    }

    private static func bestOpenDay(
        for miss: MissedTrainingDay,
        openDays: [Date],
        program: TrainingProgramState,
        completedSessions: [WorkoutSession],
        workoutsById: [UUID: Workout],
        exercisesById: [UUID: Exercise],
        ignoringDayKeys: Set<String>,
        now: Date,
        calendar: Calendar
    ) -> Date? {
        guard !openDays.isEmpty else { return nil }
        let missedWorkout = workoutsById[miss.planRef.libraryWorkoutId]
        let ranked = openDays.sorted { lhs, rhs in
            let left = placementScore(
                workout: missedWorkout,
                date: lhs,
                program: program,
                completedSessions: completedSessions,
                workoutsById: workoutsById,
                exercisesById: exercisesById,
                ignoringDayKeys: ignoringDayKeys,
                now: now,
                calendar: calendar
            )
            let right = placementScore(
                workout: missedWorkout,
                date: rhs,
                program: program,
                completedSessions: completedSessions,
                workoutsById: workoutsById,
                exercisesById: exercisesById,
                ignoringDayKeys: ignoringDayKeys,
                now: now,
                calendar: calendar
            )
            if left != right { return left > right }
            return lhs < rhs
        }
        return ranked.first
    }

    /// Higher is better. Penalizes back-to-back overlap with adjacent planned or completed primaries.
    private static func placementScore(
        workout: Workout?,
        date: Date,
        program: TrainingProgramState,
        completedSessions: [WorkoutSession],
        workoutsById: [UUID: Workout],
        exercisesById: [UUID: Exercise],
        ignoringDayKeys: Set<String>,
        now: Date,
        calendar: Calendar
    ) -> Double {
        guard let workout else { return 0 }
        let report = MuscleRecoveryGuardrailEngine.evaluate(
            workout: workout,
            targetDate: date,
            sessions: completedSessions,
            exercisesById: exercisesById,
            now: now,
            calendar: calendar
        )
        var score = MuscleRecoveryGuardrailEngine.freshnessScore(
            for: workout,
            cardsByGroup: Dictionary(
                uniqueKeysWithValues: MuscleVolumeRecoveryEngine.report(
                    sessions: completedSessions,
                    exercisesById: exercisesById,
                    window: .rollingSevenDays,
                    readiness: nil,
                    now: MuscleRecoveryGuardrailEngine.evaluationInstant(
                        targetDate: date,
                        now: now,
                        calendar: calendar
                    ),
                    calendar: calendar
                ).cards.map { ($0.group, $0) }
            ),
            exercisesById: exercisesById
        )
        switch report.severity {
        case .clear:
            score += 20
        case .caution:
            score += 5
        case .highFatigue:
            score -= 15
        case .recoveryConflict:
            score -= 25
        }

        let roles = MuscleRecoveryGuardrailEngine.muscleRoles(for: workout, exercisesById: exercisesById)
        for offset in [-1, 1] {
            guard let neighbor = calendar.date(byAdding: .day, value: offset, to: date) else { continue }
            let neighborKey = TrainingProgramState.dayKey(for: neighbor, calendar: calendar)
            if ignoringDayKeys.contains(neighborKey) { continue }
            let neighborMuscles = primaryMuscles(
                on: neighbor,
                program: program,
                completedSessions: completedSessions,
                workoutsById: workoutsById,
                exercisesById: exercisesById,
                now: now,
                calendar: calendar
            )
            if !roles.primary.isDisjoint(with: neighborMuscles) {
                score -= 40
            }
        }
        return score
    }

    private static func swapScore(
        miss: MissedTrainingDay,
        destination: Date,
        missedWorkout: Workout?,
        program: TrainingProgramState,
        completedSessions: [WorkoutSession],
        workoutsById: [UUID: Workout],
        exercisesById: [UUID: Exercise],
        ignoringDayKeys: Set<String>,
        now: Date,
        calendar: Calendar
    ) -> Double {
        placementScore(
            workout: missedWorkout,
            date: destination,
            program: program,
            completedSessions: completedSessions,
            workoutsById: workoutsById,
            exercisesById: exercisesById,
            ignoringDayKeys: ignoringDayKeys,
            now: now,
            calendar: calendar
        )
    }

    private static func primaryMuscles(
        on date: Date,
        program: TrainingProgramState,
        completedSessions: [WorkoutSession],
        workoutsById: [UUID: Workout],
        exercisesById: [UUID: Exercise],
        now: Date,
        calendar: Calendar
    ) -> Set<CanonicalMuscleGroup> {
        if hasCompletedWorkout(on: date, sessions: completedSessions, calendar: calendar) {
            var groups: Set<CanonicalMuscleGroup> = []
            for session in completedSessions where session.isCompleted {
                let stamp = session.endTime ?? session.startTime
                guard calendar.isDate(stamp, inSameDayAs: date) else { continue }
                groups.formUnion(
                    MuscleRecoveryGuardrailEngine.muscleRoles(
                        for: session.workout,
                        exercisesById: exercisesById
                    ).primary
                )
            }
            return groups
        }
        if case .workout(let ref) = resolve(date: date, program: program, now: now, calendar: calendar),
           let workout = workoutsById[ref.libraryWorkoutId] {
            return MuscleRecoveryGuardrailEngine.muscleRoles(for: workout, exercisesById: exercisesById).primary
        }
        return []
    }

    static func hasCompletedWorkout(
        on day: Date,
        sessions: [WorkoutSession],
        calendar: Calendar
    ) -> Bool {
        sessions.contains { session in
            guard session.isCompleted else { return false }
            let stamp = session.endTime ?? session.startTime
            return calendar.isDate(stamp, inSameDayAs: day)
        }
    }

    private static func weekdayLabel(_ date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE d MMM"
        return formatter.string(from: date)
    }
}

extension WorkoutPlanRef: @unchecked Sendable {}
extension ScheduleDayIntent: @unchecked Sendable {}
extension ScheduleDayOverride: @unchecked Sendable {}

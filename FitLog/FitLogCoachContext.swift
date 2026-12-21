//
//  FitLogCoachContext.swift
//  FitLog
//
//  Bounded text snapshot of user data for the in-app AI coach (no API keys or PII beyond workout content).
//

import Foundation

/// Cache-friendly coach snapshot: a date-stable prefix plus a short volatile tail.
struct CoachContextPayload: Equatable, Sendable {
    let stablePrefix: String
    let volatileTail: String
}

extension DataManager {
    /// Compact snapshot for the coach model; capped to limit tokens and cost.
    func coachDataContextSnapshot(maxCharacters: Int = 14_000) -> String {
        let cal = Calendar.current
        let engine = TrainingScheduleEngine(calendar: cal)
        let today = Date()
        let todayResolved = engine.resolve(date: today, program: trainingProgram)
        let todayLabel: String = {
            switch todayResolved {
            case .rest:
                return "Rest day"
            case .unscheduled:
                return "No workout scheduled (off)"
            case .workout(let ref):
                return "Workout: \(planLabel(for: ref))"
            }
        }()

        var lines: [String] = []
        lines.append("# \(AppBrand.name) snapshot")
        lines.append("Generated (device local date): \(today.formatted(date: .abbreviated, time: .omitted))")
        lines.append("")
        lines.append("## Today’s plan (from calendar)")
        lines.append(todayLabel)
        lines.append("")

        lines.append("## Training program")
        if trainingProgram.cycleEntries.isEmpty {
            lines.append("- Split cycle: (not configured)")
        } else {
            let names = trainingProgram.cycleEntries.map { planLabel(for: $0) }
            lines.append("- Split cycle (order): \(names.joined(separator: " → "))")
        }
        lines.append("- Sessions per week: \(trainingProgram.sessionsPerWeek)")
        if trainingProgram.preferredWeekdays.isEmpty {
            lines.append("- Preferred training days: (none — app uses Mon–Fri pool for defaults)")
        } else {
            let wdNames = trainingProgram.preferredWeekdays.sorted().map { Self.weekdayLabel($0, calendar: cal) }
            lines.append("- Preferred weekdays: \(wdNames.joined(separator: ", "))")
        }
        lines.append("- Rotation anchor (local day): \(trainingProgram.anchorDayKey)")
        lines.append("- Day overrides: \(trainingProgram.dayOverrides.count) entries; week overrides: \(trainingProgram.weekOverrides.count) weeks")
        lines.append("")

        lines.append("## Workouts (\(userWorkouts.count))")
        for w in userWorkouts {
            lines.append("### \(w.name) (\(w.listDetailSubtitle))")
            if w.exercises.isEmpty {
                lines.append("- (empty)")
                continue
            }
            for we in w.exercises {
                if we.isOpenSlot, case .flexible(let b) = we.resolution {
                    let muscles = b.targetedMuscles.prefix(4).map(\.rawValue).joined(separator: ", ")
                    let role = b.exerciseRole?.rawValue ?? "any"
                    let pat = b.movementPattern?.rawValue ?? "any"
                    lines.append("- [open slot] \(b.label): \(we.recommendedSets)×\(we.recommendedReps), rest \(we.defaultRestTime)s — muscles: \(muscles), role: \(role), pattern: \(pat)")
                } else if case .flexible(let b) = we.resolution, b.defaultExerciseId != nil {
                    let exName = displayName(for: we)
                    let muscles: String
                    if let eid = b.defaultExerciseId, let ex = globalExercises.first(where: { $0.id == eid }) {
                        muscles = ex.targetedMuscles.prefix(4).map(\.rawValue).joined(separator: ", ")
                    } else {
                        muscles = ""
                    }
                    let slotNote = b.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : " (slot: \(b.label))"
                    lines.append("- \(exName)\(slotNote): \(we.recommendedSets)×\(we.recommendedReps), rest \(we.defaultRestTime)s\(muscles.isEmpty ? "" : " — muscles: \(muscles)")")
                } else {
                    let exName = displayName(for: we)
                    let muscles: String
                    if let snap = we.snapshot, let ex = resolveExercise(for: snap) {
                        muscles = ex.targetedMuscles.prefix(4).map(\.rawValue).joined(separator: ", ")
                    } else {
                        muscles = ""
                    }
                    lines.append("- \(exName): \(we.recommendedSets)×\(we.recommendedReps), rest \(we.defaultRestTime)s\(muscles.isEmpty ? "" : " — muscles: \(muscles)")")
                }
            }
        }
        lines.append("")

        let customExercises = globalExercises.filter(\.isCustom)
        lines.append("## Exercise library")
        lines.append("- Total exercises in library: \(globalExercises.count) (\(customExercises.count) custom)")
        lines.append("")

        let sortedSessions = completedSessions.sorted { ($0.endTime ?? $0.startTime) > ($1.endTime ?? $1.startTime) }
        let recent = sortedSessions.prefix(12)
        lines.append("## Recent completed sessions (newest first, up to 12)")
        if recent.isEmpty {
            lines.append("- None yet")
        } else {
            for s in recent {
                let end = s.endTime ?? s.startTime
                let dateStr = end.formatted(date: .abbreviated, time: .shortened)
                let setCount = s.exerciseLogs.reduce(0) { $0 + $1.loggedSets.count }
                lines.append("- \(dateStr): \(s.workout.name), \(setCount) sets logged, \(s.exerciseLogs.count) exercises")
            }
        }

        lines.append("")
        lines.append("## Rolling summary")
        lines.append("- Completed sessions in last 7 days (by end time): \(workoutsThisWeek)")

        var text = lines.joined(separator: "\n")
        if text.count > maxCharacters {
            text = String(text.prefix(maxCharacters)) + "\n… (snapshot truncated)"
        }
        return LimitationCoachSnapshot.appendingBlock(
            to: text,
            flaggedToday: limitationFlaggedToday()
        )
    }

    /// Compact, cache-friendly snapshot. `stablePrefix` stays byte-identical across turns and calendar days when workout data is unchanged.
    func coachDataContextSnapshotV2(
        maxStableCharacters: Int = 6_000,
        now: Date = Date(),
        calendar: Calendar = .current,
        activeSession: WorkoutSession? = nil,
        maxGroundingCharacters: Int = CoachSnapshotBuilder.defaultMaxGroundingCharacters
    ) -> CoachContextPayload {
        let completed = completedSessions
            .filter(\.isCompleted)
            .sorted { lhs, rhs in
                let l = lhs.endTime ?? lhs.startTime
                let r = rhs.endTime ?? rhs.startTime
                if l != r { return l > r }
                return lhs.id.uuidString < rhs.id.uuidString
            }

        var preamble: [String] = []
        preamble.append("# \(AppBrand.name) snapshot")
        preamble.append(compactProgramLine(calendar: calendar))
        if trainingProgram.dayOverrides.count > 0 || trainingProgram.weekOverrides.count > 0 {
            preamble.append(
                "Overrides: \(trainingProgram.dayOverrides.count) days, \(trainingProgram.weekOverrides.count) weeks"
            )
        }
        let customCount = globalExercises.filter(\.isCustom).count
        preamble.append("Library: \(globalExercises.count) exercises (\(customCount) custom)")

        var workoutBlocks: [[String]] = []
        if userWorkouts.isEmpty {
            workoutBlocks.append(["## Workouts (0)", "(none)"])
        } else {
            var headerPlaced = false
            for workout in userWorkouts {
                var block: [String] = []
                if !headerPlaced {
                    block.append("## Workouts (\(userWorkouts.count))")
                    headerPlaced = true
                }
                block.append(contentsOf: compactWorkoutLines(workout))
                workoutBlocks.append(block)
            }
        }

        var trailing: [String] = []
        trailing.append("## Recent")
        if completed.isEmpty {
            trailing.append("None yet")
        } else {
            for session in completed.prefix(3) {
                trailing.append(compactRecentSessionLine(session, calendar: calendar))
            }
            let aggregateLines = compactPriorSessionAggregates(completed: completed, calendar: calendar)
            if !aggregateLines.isEmpty {
                trailing.append("## Prior")
                trailing.append(contentsOf: aggregateLines)
            }
        }

        let stablePrefix = Self.capStablePrefix(
            preamble: preamble,
            workoutBlocks: workoutBlocks,
            trailing: trailing,
            maxCharacters: max(0, maxStableCharacters)
        )

        let todayResolved = TrainingScheduleEngine(calendar: calendar).resolve(date: now, program: trainingProgram)
        let todayPlan: String = {
            switch todayResolved {
            case .rest:
                return "Rest day"
            case .unscheduled:
                return "No workout scheduled (off)"
            case .workout(let ref):
                return "Workout: \(planLabel(for: ref))"
            }
        }()
        let asOf = Self.isoDayString(now, calendar: calendar)
        let sessionsLast7d = completedSessionsLast7Days(now: now)
        var volatileTail = "As of \(asOf); today: \(todayPlan); sessions last 7d: \(sessionsLast7d)"
        let activeLimitations = LimitationCoachSnapshot.activeLimitations()
        let grounding = CoachSnapshotBuilder.serializedGrounding(
            dataVM: self,
            now: now,
            calendar: calendar,
            activeSession: activeSession,
            maxCharacters: maxGroundingCharacters,
            activeLimitations: activeLimitations
        )
        if !grounding.isEmpty {
            volatileTail += "\n" + grounding
        }
        volatileTail = LimitationCoachSnapshot.appendingBlock(
            to: volatileTail,
            flaggedToday: limitationFlaggedToday(now: now, calendar: calendar)
        )

        return CoachContextPayload(stablePrefix: stablePrefix, volatileTail: volatileTail)
    }

    fileprivate func limitationFlaggedToday(
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [(name: String, mode: LimitationMode)] {
        let resolved = TrainingScheduleEngine(calendar: calendar).resolve(
            date: now,
            program: trainingProgram
        )
        let workout: Workout? = {
            guard case .workout(let ref) = resolved else { return nil }
            return self.workout(id: ref.libraryWorkoutId)
        }()
        return LimitationCoachSnapshot.flaggedToday(
            workout: workout,
            limitations: LimitationCoachSnapshot.activeLimitations(),
            displayName: { self.displayName(for: $0) },
            resolveExercise: { row in
                if let snapshot = row.snapshot {
                    return self.resolveExercise(for: snapshot)
                }
                if let exerciseId = row.exerciseId {
                    return self.globalExercises.first { $0.id == exerciseId }
                }
                return nil
            }
        )
    }

    fileprivate static func weekdayLabel(_ weekday: Int, calendar: Calendar) -> String {
        let symbols = calendar.weekdaySymbols
        guard weekday >= 1, weekday <= symbols.count else { return "\(weekday)" }
        return symbols[weekday - 1]
    }

    // MARK: - V2 compaction helpers

    private static let defaultRestSeconds = 90
    private static let priorSessionWindowDays = 14
    private static let recentSessionDetailCount = 3
    private static let snapshotSessionLimit = 12

    private func compactProgramLine(calendar: Calendar) -> String {
        let split: String
        if trainingProgram.cycleEntries.isEmpty {
            split = "(not configured)"
        } else {
            split = trainingProgram.cycleEntries.map { planLabel(for: $0) }.joined(separator: " → ")
        }
        let days: String
        if trainingProgram.preferredWeekdays.isEmpty {
            days = "Mon–Fri"
        } else {
            days = trainingProgram.preferredWeekdays.sorted().map { Self.compactWeekdayLabel($0) }.joined(separator: ", ")
        }
        return "Split: \(split) | \(trainingProgram.sessionsPerWeek)x/wk | \(days)"
    }

    private func compactWorkoutLines(_ workout: Workout) -> [String] {
        if workout.exercises.isEmpty {
            return ["\(workout.name) (0): (empty)"]
        }
        let parts = workout.exercises.map { compactExerciseToken($0) }
        var lines = ["\(workout.name) (\(workout.exercises.count)): \(parts.joined(separator: "; "))"]
        let muscles = compactMuscleLegend(for: workout)
        if !muscles.isEmpty {
            lines.append("Muscles: \(muscles)")
        }
        return lines
    }

    private func compactExerciseToken(_ we: WorkoutExercise) -> String {
        let scheme = "\(we.recommendedSets)x\(we.recommendedReps)"
        let rest = we.defaultRestTime == Self.defaultRestSeconds ? "" : " r\(we.defaultRestTime)"
        if we.isOpenSlot, case .flexible(let blueprint) = we.resolution {
            let muscles = blueprint.targetedMuscles.prefix(4).map(\.rawValue).joined(separator: ", ")
            let role = blueprint.exerciseRole?.rawValue ?? "any"
            let label = blueprint.label.trimmingCharacters(in: .whitespacesAndNewlines)
            let slotLabel = label.isEmpty ? "slot" : label
            let musclePart = muscles.isEmpty ? "any" : muscles
            return "[slot: \(slotLabel) -> \(musclePart), \(role)] \(scheme)\(rest)"
        }
        return "\(displayName(for: we)) \(scheme)\(rest)"
    }

    private func compactMuscleLegend(for workout: Workout) -> String {
        var seen = Set<String>()
        var ordered: [String] = []
        for we in workout.exercises {
            let muscles: [MuscleGroup]
            if we.isOpenSlot, case .flexible(let blueprint) = we.resolution {
                muscles = Array(blueprint.targetedMuscles.prefix(4))
            } else if let snap = we.snapshot, let exercise = resolveExercise(for: snap) {
                muscles = Array(exercise.targetedMuscles.prefix(4))
            } else if case .flexible(let blueprint) = we.resolution,
                      let exerciseId = blueprint.defaultExerciseId,
                      let exercise = globalExercises.first(where: { $0.id == exerciseId }) {
                muscles = Array(exercise.targetedMuscles.prefix(4))
            } else {
                muscles = []
            }
            for muscle in muscles {
                if seen.insert(muscle.rawValue).inserted {
                    ordered.append(muscle.rawValue)
                }
            }
        }
        return ordered.joined(separator: ", ")
    }

    private func compactRecentSessionLine(_ session: WorkoutSession, calendar: Calendar) -> String {
        let end = session.endTime ?? session.startTime
        let dateStr = Self.monthDayString(end, calendar: calendar)
        let setCount = session.exerciseLogs.reduce(0) { $0 + $1.loggedSets.count }
        return "\(dateStr) \(session.workout.name) \(setCount) sets"
    }

    /// Aggregates sessions 4–12 using a window anchored to the latest session date, never `now`.
    private func compactPriorSessionAggregates(completed: [WorkoutSession], calendar: Calendar) -> [String] {
        guard completed.count > Self.recentSessionDetailCount else { return [] }
        let latestDate = completed[0].endTime ?? completed[0].startTime
        guard let windowStart = calendar.date(byAdding: .day, value: -Self.priorSessionWindowDays, to: calendar.startOfDay(for: latestDate)) else {
            return []
        }
        let prior = Array(completed.dropFirst(Self.recentSessionDetailCount).prefix(Self.snapshotSessionLimit - Self.recentSessionDetailCount))
        let inWindow = prior.filter { session in
            let end = session.endTime ?? session.startTime
            return end >= windowStart
        }
        guard !inWindow.isEmpty else { return [] }

        var grouped: [String: (count: Int, sets: Int)] = [:]
        var order: [String] = []
        for session in inWindow {
            let name = session.workout.name
            let sets = session.exerciseLogs.reduce(0) { $0 + $1.loggedSets.count }
            if var current = grouped[name] {
                current.count += 1
                current.sets += sets
                grouped[name] = current
            } else {
                order.append(name)
                grouped[name] = (1, sets)
            }
        }
        return order.sorted().compactMap { name in
            guard let stats = grouped[name], stats.count > 0 else { return nil }
            let avg = Int((Double(stats.sets) / Double(stats.count)).rounded())
            return "\(name): \(stats.count)x in 14d, avg \(avg) sets"
        }
    }

    private func completedSessionsLast7Days(now: Date) -> Int {
        let cutoff = now.addingTimeInterval(-7 * 24 * 60 * 60)
        return completedSessions.filter { session in
            guard let end = session.endTime else { return false }
            return end > cutoff && end <= now
        }.count
    }

    private static func capStablePrefix(
        preamble: [String],
        workoutBlocks: [[String]],
        trailing: [String],
        maxCharacters: Int
    ) -> String {
        func assemble(keptBlocks: [[String]], omitted: Int, trailingLines: [String], preambleLines: [String]) -> String {
            var lines = preambleLines
            for block in keptBlocks {
                lines.append(contentsOf: block)
            }
            if omitted > 0 {
                lines.append("(+\(omitted) more workouts omitted)")
            }
            lines.append(contentsOf: trailingLines)
            return lines.joined(separator: "\n")
        }

        var keptBlocks = workoutBlocks
        var omitted = 0
        var trailingLines = trailing
        var preambleLines = preamble
        var text = assemble(keptBlocks: keptBlocks, omitted: omitted, trailingLines: trailingLines, preambleLines: preambleLines)
        if text.count <= maxCharacters { return text }

        while !keptBlocks.isEmpty {
            keptBlocks.removeLast()
            omitted += 1
            text = assemble(keptBlocks: keptBlocks, omitted: omitted, trailingLines: trailingLines, preambleLines: preambleLines)
            if text.count <= maxCharacters { return text }
        }

        while !trailingLines.isEmpty {
            trailingLines.removeLast()
            text = assemble(keptBlocks: keptBlocks, omitted: omitted, trailingLines: trailingLines, preambleLines: preambleLines)
            if text.count <= maxCharacters { return text }
        }

        while preambleLines.count > 1 {
            preambleLines.removeLast()
            text = assemble(keptBlocks: keptBlocks, omitted: omitted, trailingLines: trailingLines, preambleLines: preambleLines)
            if text.count <= maxCharacters { return text }
        }

        if let first = preambleLines.first, first.count <= maxCharacters {
            return first
        }
        return ""
    }

    private static func compactWeekdayLabel(_ weekday: Int) -> String {
        let names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        guard weekday >= 1, weekday <= names.count else { return "\(weekday)" }
        return names[weekday - 1]
    }

    private static func isoDayString(_ date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private static func monthDayString(_ date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date)
    }
}

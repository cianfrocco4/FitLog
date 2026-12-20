//
//  WorkoutAnalyticsCalculator.swift
//  FitLog
//
//  Pure, stateless week-summary and training-load calculations.
//  Callers supply completed sessions, clocks, calendars, and goal inputs.
//

import Foundation

enum WorkoutAnalyticsCalculator {

    // MARK: - Nested snapshots

    struct WeekAtAGlance: Equatable {
        let isoWeekKey: String
        let days: [(date: Date, weekday: Int, hasWorkout: Bool)]
        let completedCount: Int
        let weeklyGoal: Int?

        static func == (lhs: WeekAtAGlance, rhs: WeekAtAGlance) -> Bool {
            lhs.isoWeekKey == rhs.isoWeekKey
                && lhs.completedCount == rhs.completedCount
                && lhs.weeklyGoal == rhs.weeklyGoal
                && lhs.days.elementsEqual(rhs.days) { a, b in
                    a.date == b.date && a.weekday == b.weekday && a.hasWorkout == b.hasWorkout
                }
        }
    }

    /// ISO-week snapshot for the Home recap card (current vs prior week).
    struct WeeklyRecapSummary: Equatable {
        let isoWeekKey: String
        let sessionsThisWeek: Int
        let sessionsPriorWeek: Int
        /// Sum of `LoggedSet.totalVolumeLoad` (pounds × reps) for the week.
        let volumeThisWeekLbRep: Double
        let volumePriorWeekLbRep: Double
        let setsThisWeek: Int
        let weeklyGoal: Int?
        /// Whether sessions credited toward the weekly goal reached the target.
        /// Uses dynamic-program training/flex-day counting when that goal is active.
        let metWeeklyGoal: Bool

        /// Show the celebration / summary card when the user actually trained this week.
        var shouldShowRecapCard: Bool { sessionsThisWeek > 0 }

        var volumeChangeFraction: Double? {
            guard volumePriorWeekLbRep > 1 else { return nil }
            return (volumeThisWeekLbRep - volumePriorWeekLbRep) / volumePriorWeekLbRep
        }
    }

    // MARK: - Rolling week / training load

    static func workoutsThisWeek(
        completedSessions: [WorkoutSession],
        now: Date = Date()
    ) -> Int {
        let sevenDaysAgo = now.addingTimeInterval(-7 * 24 * 60 * 60)
        return completedSessions.filter { ($0.endTime ?? now) > sevenDaysAgo }.count
    }

    /// Hard sets in the last 72 hours and a typical 72h baseline for readiness scoring.
    /// Uses `LoggedSet.countsTowardVolumeTotals` (working / drop / failure / AMRAP with reps; excludes warm-up, timed holds, and cardio).
    static func trainingLoadMetrics(
        completedSessions: [WorkoutSession],
        now: Date = Date()
    ) -> (recentHardSets: Int, typicalHardSets72h: Double) {
        let windowSeconds: TimeInterval = 72 * 60 * 60
        let baselineWindowSeconds: TimeInterval = 28 * 24 * 60 * 60
        let recentCutoff = now.addingTimeInterval(-windowSeconds)
        let baselineCutoff = now.addingTimeInterval(-baselineWindowSeconds)

        let recentHardSets = completedSessions
            .filter { ($0.endTime ?? .distantPast) >= recentCutoff }
            .reduce(0) { $0 + hardSets(in: $1) }

        let baselineSessions = completedSessions.filter { ($0.endTime ?? .distantPast) >= baselineCutoff }
        let totalBaselineHardSets = baselineSessions.reduce(0) { $0 + hardSets(in: $1) }
        let baselineDays = max(1.0, baselineWindowSeconds / (24 * 60 * 60))
        let dailyAverage = Double(totalBaselineHardSets) / baselineDays
        let typicalHardSets72h = max(6, dailyAverage * 3)

        return (recentHardSets, typicalHardSets72h)
    }

    /// Morning readiness training load: completed sessions that ended before `dayStart`.
    /// Today's finished work feeds tomorrow's score. Cold-start history blends toward an 18-set 72h prior.
    static func trainingLoadMetrics(
        completedSessions: [WorkoutSession],
        forMorningOf day: Date = Date(),
        calendar: Calendar = .current
    ) -> (recentHardSets: Int, typicalHardSets72h: Double) {
        let dayStart = calendar.startOfDay(for: day)
        let recentStart = dayStart.addingTimeInterval(-72 * 60 * 60)
        let baselineStart = calendar.date(byAdding: .day, value: -28, to: dayStart)
            ?? dayStart.addingTimeInterval(-28 * 24 * 60 * 60)

        func endedBeforeMorning(_ session: WorkoutSession) -> Date? {
            guard let endTime = session.endTime, endTime < dayStart else { return nil }
            return endTime
        }

        let recentHardSets = completedSessions
            .filter { session in
                guard let endTime = endedBeforeMorning(session) else { return false }
                return endTime >= recentStart
            }
            .reduce(0) { $0 + hardSets(in: $1) }

        let baselineSessions = completedSessions.filter { session in
            guard let endTime = endedBeforeMorning(session) else { return false }
            return endTime >= baselineStart
        }
        let totalBaselineHardSets = baselineSessions.reduce(0) { $0 + hardSets(in: $1) }

        let historyDays: Int
        if let earliestEnd = completedSessions.compactMap({ endedBeforeMorning($0) }).min() {
            let earliestDay = calendar.startOfDay(for: earliestEnd)
            let days = calendar.dateComponents([.day], from: earliestDay, to: dayStart).day ?? 0
            historyDays = min(28, max(0, days))
        } else {
            historyDays = 0
        }

        let prior72h = 18.0
        let observedDaily = Double(totalBaselineHardSets) / Double(max(historyDays, 1))
        let observedTypical = observedDaily * 3.0
        let weight = Double(historyDays) / 28.0
        let typical = weight * observedTypical + (1.0 - weight) * prior72h
        let typicalHardSets72h = max(typical, 6.0)

        return (recentHardSets, typicalHardSets72h)
    }

    /// Earliest `startTime` of today's completed sessions, plus the in-progress session when present.
    /// Only starts in `[dayStart, now)` are considered.
    static func firstWorkoutStart(
        completedSessions: [WorkoutSession],
        on day: Date,
        calendar: Calendar = .current,
        now: Date = Date(),
        activeSessionStart: Date? = nil,
        persistedActiveSessionStart: Date? = nil
    ) -> Date? {
        let dayStart = calendar.startOfDay(for: day)
        var starts = completedSessions.compactMap { session -> Date? in
            guard session.startTime >= dayStart, session.startTime < now else { return nil }
            return session.startTime
        }
        for candidate in [activeSessionStart, persistedActiveSessionStart] {
            guard let start = candidate, start >= dayStart, start < now else { continue }
            starts.append(start)
        }
        return starts.min()
    }

    // MARK: - Weekly goal / glance / recap

    /// Session goal for the week strip / recap.
    /// Prefer the active dynamic program’s busy-adjusted planned sessions; fall back to the legacy cycle
    /// only when no dynamic program is active. A fully busy week (0 planned) must not resurrect the
    /// nominal `sessionsPerWeek` target.
    static func resolvedWeeklySessionGoal(
        scorecard: WeekGoalScorecard?,
        trainingProgram: TrainingProgramState
    ) -> Int? {
        if let card = scorecard {
            guard let sessions = card.metrics.first(where: { $0.kind == .sessionsPerWeek }) else { return nil }
            let planned = Int(sessions.planned.rounded())
            return planned > 0 ? planned : nil
        }
        if !trainingProgram.cycleEntries.isEmpty {
            return min(max(1, trainingProgram.sessionsPerWeek), 7)
        }
        return nil
    }

    /// Completed sessions credited toward this week’s dynamic-program session goal, if any.
    static func dynamicProgramCompletedSessionsThisWeek(
        scorecard: WeekGoalScorecard?
    ) -> Int? {
        guard let card = scorecard,
              let sessions = card.metrics.first(where: { $0.kind == .sessionsPerWeek }) else {
            return nil
        }
        return Int(sessions.actual.rounded())
    }

    static func weekAtAGlance(
        completedSessions: [WorkoutSession],
        weeklyGoal: Int?,
        creditedSessionsThisWeek: Int?,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> WeekAtAGlance {
        let weekKey = TrainingProgramState.isoWeekKey(for: referenceDate, calendar: calendar)
        let dayStarts = TrainingProgramState.orderedCalendarDaysInWeek(containing: referenceDate, calendar: calendar)
        let weekInterval = calendar.dateInterval(of: .weekOfYear, for: referenceDate)
        let days: [(date: Date, weekday: Int, hasWorkout: Bool)] = dayStarts.map { dayStart in
            let wd = calendar.component(.weekday, from: dayStart)
            let hasWorkout = completedSessions.contains { session in
                guard let end = session.endTime else { return false }
                return calendar.isDate(end, inSameDayAs: dayStart)
            }
            return (date: dayStart, weekday: wd, hasWorkout: hasWorkout)
        }
        // When scoring against a dynamic-program weekly goal, credit only sessions on planned
        // training/flex days (same rule as ProgramGoalProgressEngine). Otherwise keep the raw
        // week count for the activity strip / greeting.
        let completed: Int
        if weeklyGoal != nil,
           let credited = creditedSessionsThisWeek {
            completed = credited
        } else if let weekInterval {
            completed = completedSessions.filter { session in
                guard let end = session.endTime else { return false }
                return end >= weekInterval.start && end < weekInterval.end
            }.count
        } else {
            completed = 0
        }
        return WeekAtAGlance(isoWeekKey: weekKey, days: days, completedCount: completed, weeklyGoal: weeklyGoal)
    }

    /// Most recent completion date for sessions tied to a library workout id.
    static func lastCompletedDate(
        completedSessions: [WorkoutSession],
        forLibraryWorkoutId libraryId: UUID
    ) -> Date? {
        completedSessions.compactMap { session -> Date? in
            guard let end = session.endTime else { return nil }
            if session.sessionPlanOrigin?.libraryWorkoutId == libraryId { return end }
            return nil
        }.max()
    }

    /// Unique library workout ids from recent completed sessions, most recent first.
    static func recentCompletedLibraryWorkoutIds(
        completedSessions: [WorkoutSession],
        limit: Int = 4
    ) -> [UUID] {
        var seen = Set<UUID>()
        var result: [UUID] = []
        let sorted = completedSessions
            .filter { $0.isCompleted }
            .sorted { ($0.endTime ?? .distantPast) > ($1.endTime ?? .distantPast) }
        for session in sorted {
            guard let id = session.sessionPlanOrigin?.libraryWorkoutId else { continue }
            if seen.insert(id).inserted {
                result.append(id)
                if result.count >= limit { break }
            }
        }
        return result
    }

    static func weeklyRecapSummary(
        completedSessions: [WorkoutSession],
        weeklyGoal: Int?,
        creditedSessionsThisWeek: Int?,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> WeeklyRecapSummary? {
        let weekKey = TrainingProgramState.isoWeekKey(for: referenceDate, calendar: calendar)
        guard let weekInterval = calendar.dateInterval(of: .weekOfYear, for: referenceDate) else { return nil }

        let priorStart = calendar.date(byAdding: .weekOfYear, value: -1, to: weekInterval.start) ?? weekInterval.start
        let priorEnd = weekInterval.start

        func sessionsEnding(in range: Range<Date>) -> [WorkoutSession] {
            completedSessions.filter { session in
                guard let end = session.endTime else { return false }
                return end >= range.lowerBound && end < range.upperBound
            }
        }

        func aggregateVolumeAndSets(_ sessions: [WorkoutSession]) -> (volume: Double, sets: Int) {
            var vol = 0.0
            var setCount = 0
            for s in sessions {
                for log in s.exerciseLogs {
                    for st in log.loggedSets {
                        vol += st.totalVolumeLoad
                        setCount += 1
                    }
                }
            }
            return (vol, setCount)
        }

        let thisWeekSessions = sessionsEnding(in: weekInterval.start..<weekInterval.end)
        let priorWeekSessions = sessionsEnding(in: priorStart..<priorEnd)

        let thisAgg = aggregateVolumeAndSets(thisWeekSessions)
        let priorAgg = aggregateVolumeAndSets(priorWeekSessions)

        // Align "Goal met" with ProgramGoalProgressEngine: when a weekly goal is in play,
        // only count completions on resolved training/flex days.
        let sessionsTowardGoal = creditedSessionsThisWeek ?? thisWeekSessions.count
        let metGoal = weeklyGoal.map { sessionsTowardGoal >= $0 } ?? false

        return WeeklyRecapSummary(
            isoWeekKey: weekKey,
            sessionsThisWeek: thisWeekSessions.count,
            sessionsPriorWeek: priorWeekSessions.count,
            volumeThisWeekLbRep: thisAgg.volume,
            volumePriorWeekLbRep: priorAgg.volume,
            setsThisWeek: thisAgg.sets,
            weeklyGoal: weeklyGoal,
            metWeeklyGoal: metGoal
        )
    }

    // MARK: - Helpers

    private static func hardSets(in session: WorkoutSession) -> Int {
        session.exerciseLogs.flatMap(\.loggedSets).filter(\.countsTowardVolumeTotals).count
    }
}

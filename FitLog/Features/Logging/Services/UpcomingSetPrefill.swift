//
//  UpcomingSetPrefill.swift
//  FitLog
//
//  Shared upcoming-set weight/reps prefill used by the iPhone pull-up sheet
//  and the Watch workout snapshot so the two surfaces cannot drift.
//

import Foundation

enum UpcomingSetPrefill {
    struct Values: Equatable {
        /// Canonical stored pounds, matching `LoggedSet.weight`.
        var storedPounds: Double
        var reps: Int
    }

    /// Template, then previous-session match, then last in-session set, else zeros.
    /// Mirrors `CurrentWorkoutPullUpSheet.prefillInlineWeightReps` before display conversion.
    static func weightAndReps(
        for log: ExerciseLog,
        priorSessionSets: [LoggedSet],
        upcomingSetType: ExerciseSetType = .working
    ) -> Values {
        if let template = log.prefilledSetForUpcomingLog() {
            return Values(storedPounds: template.weight, reps: template.reps)
        }
        if let prior = InlineWorkoutPrefillSelection.priorSet(
            upcomingSetIndex: log.loggedSets.count,
            priorSessionSets: priorSessionSets,
            currentSets: log.loggedSets,
            upcomingSetType: upcomingSetType
        ) {
            return Values(storedPounds: prior.weight, reps: prior.reps)
        }
        if let last = lastLoggedSet(for: log, upcomingSetType: upcomingSetType) {
            return Values(storedPounds: last.weight, reps: last.reps)
        }
        return Values(storedPounds: 0, reps: 0)
    }

    /// Last in-session row that can seed the upcoming draft.
    /// Working drafts skip warm-ups so a Coach ramp cannot become the next working load
    /// when there is no repeat template and no prior session.
    static func lastLoggedSet(
        for log: ExerciseLog,
        upcomingSetType: ExerciseSetType
    ) -> LoggedSet? {
        if upcomingSetType == .warmup {
            return log.loggedSets.last(where: { $0.setType == .warmup })
        }
        return log.loggedSets.last(where: { $0.setType != .warmup })
    }
}

enum PreviousSessionPrefillLookup {
    /// Previous-session sets for inline / Watch prefill.
    /// Same order as the pull-up sheet: last performance for this row, then last completed log.
    static func sets(
        for log: ExerciseLog,
        exerciseIndex: Int,
        session: WorkoutSession,
        libraryWorkout: Workout?,
        completedSessions: [WorkoutSession]
    ) -> [LoggedSet] {
        if let performance = PriorWorkoutSubstitutionLookup.lastPerformance(
            for: log,
            exerciseIndex: exerciseIndex,
            session: session,
            libraryWorkout: libraryWorkout,
            completedSessions: completedSessions
        ) {
            return performance.sets
        }
        return lastCompletedLog(
            for: log,
            currentWorkoutId: session.workout.id,
            completedSessions: completedSessions
        )?.loggedSets ?? []
    }

    static func libraryWorkout(
        for session: WorkoutSession,
        workoutById: (UUID) -> Workout?
    ) -> Workout? {
        PriorWorkoutSubstitutionLookup.libraryWorkout(for: session, workoutById: workoutById)
    }

    /// Most recent completed log for this exercise: same workout first, then any workout.
    static func lastCompletedLog(
        for currentLog: ExerciseLog,
        currentWorkoutId: UUID,
        completedSessions: [WorkoutSession]
    ) -> ExerciseLog? {
        let matchIds: Set<UUID> = {
            var ids = Set<UUID>()
            if let eid = currentLog.workoutExercise.exerciseId { ids.insert(eid) }
            if let sid = currentLog.workoutExercise.snapshot?.exerciseId { ids.insert(sid) }
            return ids
        }()
        guard !matchIds.isEmpty else { return nil }

        func logMatchesPastEntry(_ log: ExerciseLog) -> Bool {
            if let eid = log.workoutExercise.exerciseId, matchIds.contains(eid) { return true }
            if let sid = log.workoutExercise.snapshot?.exerciseId, matchIds.contains(sid) { return true }
            return false
        }

        func latestLog(in sessions: [WorkoutSession]) -> ExerciseLog? {
            var latest: (ExerciseLog, Date)?
            for session in sessions {
                for log in session.exerciseLogs where logMatchesPastEntry(log) {
                    guard let lastSetTime = log.loggedSets.max(by: { $0.timestamp < $1.timestamp })?.timestamp else {
                        continue
                    }
                    if let existing = latest {
                        if lastSetTime > existing.1 {
                            latest = (log, lastSetTime)
                        }
                    } else {
                        latest = (log, lastSetTime)
                    }
                }
            }
            return latest?.0
        }

        let sameWorkoutSessions = completedSessions.filter { $0.workout.id == currentWorkoutId }
        if let log = latestLog(in: sameWorkoutSessions) {
            return log
        }
        return latestLog(in: completedSessions)
    }
}

//
//  CoachLocalTipInputBuilder.swift
//  FitLog
//
//  Maps the local store into a tip input. Does not touch HealthKit or the network.
//

import Foundation

@MainActor
enum CoachLocalTipInputBuilder {
    static func makeInput(
        dataVM: DataManager,
        preferences: UserPreferences,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> CoachLocalTipInput {
        let completed = dataVM.completedSessions.filter(\.isCompleted)
        let today = calendar.startOfDay(for: now)
        let weekStart = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        let window14Start = calendar.date(byAdding: .day, value: -13, to: today) ?? today
        let trainedDays = HistoryAggregator.trainedDays(from: completed, calendar: calendar)
        let sessionsLast7Days = trainedDays.filter { $0 >= weekStart && $0 <= today }.count
        let lastSessionDate = completed.compactMap(\.endTime).max()

        return CoachLocalTipInput(
            now: now,
            calendar: calendar,
            completedSessionCount: completed.count,
            trainedDays: trainedDays,
            lastSessionDate: lastSessionDate,
            sessionsLast7Days: sessionsLast7Days,
            readiness: qualifyingReadiness(
                dataVM.readinessStore.load(dayKey: TrainingProgramState.dayKey(for: now, calendar: calendar))
            ),
            bucketHardSets14d: hardSetBuckets(
                sessions: completed,
                windowStart: window14Start,
                today: today,
                calendar: calendar,
                dataVM: dataVM
            ),
            progressionCandidate: progressionCandidate(in: completed, dataVM: dataVM),
            weightUnit: preferences.weightDisplayUnit,
            hasSavedWorkoutsOrProgram: !dataVM.userWorkouts.isEmpty || dataVM.dynamicProgramState != nil
        )
    }

    /// Ignore placeholder and training-load-only snapshots so a score without Apple Health
    /// does not produce low-readiness copy.
    private static func qualifyingReadiness(_ score: ReadinessScore?) -> CoachTipReadiness? {
        guard let score, score.score > 0 else { return nil }
        let hasSignalBesidesTrainingLoad = score.components.contains { component in
            component.isAvailable && component.kind != .trainingLoad
        }
        guard hasSignalBesidesTrainingLoad else { return nil }
        return CoachTipReadiness(score: score.score, band: score.band)
    }

    private static func hardSetBuckets(
        sessions: [WorkoutSession],
        windowStart: Date,
        today: Date,
        calendar: Calendar,
        dataVM: DataManager
    ) -> [String: Int] {
        var counts: [String: Int] = [:]
        for session in sessions {
            guard let end = session.endTime else { continue }
            let day = calendar.startOfDay(for: end)
            guard day >= windowStart, day <= today else { continue }
            for log in session.exerciseLogs {
                guard let exercise = HistoryAggregator.resolvedExerciseForHistoryAnalytics(log: log, dataVM: dataVM) else {
                    continue
                }
                let hardSets = log.loggedSets.filter(\.countsTowardVolumeTotals).count
                guard hardSets > 0 else { continue }
                let bucket = exercise.targetedMuscles.first?.exerciseBucket ?? "Other"
                counts[bucket, default: 0] += hardSets
            }
        }
        return counts
    }

    /// First increase suggestion in the most recent completed session.
    private static func progressionCandidate(
        in sessions: [WorkoutSession],
        dataVM: DataManager
    ) -> CoachTipProgression? {
        guard let latest = sessions.max(by: { lhs, rhs in
            (lhs.endTime ?? .distantPast) < (rhs.endTime ?? .distantPast)
        }) else { return nil }

        for log in latest.exerciseLogs {
            guard let suggestion = dataVM.progressionSuggestion(for: log.workoutExercise),
                  suggestion.direction == .increase,
                  let suggestedWeight = suggestion.suggestedWeight else { continue }
            let name = dataVM.displayName(for: log.workoutExercise)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return CoachTipProgression(
                exerciseName: name.isEmpty ? "this exercise" : name,
                suggestedWeightPounds: suggestedWeight,
                targetReps: suggestion.targetReps
            )
        }
        return nil
    }
}

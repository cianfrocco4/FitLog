//
//  AdaptiveOverloadSessionLookup.swift
//  FitLog
//
//  Builds AdaptiveOverloadEngine input from completed history.
//  The live session is omitted so a first set logged today cannot
//  erase a 14- or 28-day comeback recommendation.
//

import Foundation

enum AdaptiveOverloadSessionLookup {
    static func recentSnapshots(
        exerciseId: UUID,
        completedSessions: [WorkoutSession],
        currentSession: WorkoutSession? = nil,
        limit: Int = 4,
        skipRecords: [ExerciseSkipRecord] = ExerciseSkipReasonLookup.records()
    ) -> [ExerciseSessionSnapshot] {
        var snapshots: [ExerciseSessionSnapshot] = []

        let completed = completedSessions
            .filter(\.isCompleted)
            .sorted { lhs, rhs in
                let left = lhs.endTime ?? lhs.startTime
                let right = rhs.endTime ?? rhs.startTime
                if left != right { return left > right }
                return lhs.id.uuidString > rhs.id.uuidString
            }

        for session in completed {
            if session.id == currentSession?.id { continue }
            if ExerciseSkipProgressionFilter.excludesFromProgression(
                sessionID: session.id,
                exerciseID: exerciseId,
                records: skipRecords
            ) {
                continue
            }
            guard let snap = snapshot(for: exerciseId, in: session) else { continue }
            snapshots.append(snap)
            if snapshots.count >= limit { break }
        }

        return snapshots
    }

    /// Matches `AdaptiveOverloadEngine`: newest snapshot that still has working sets, using `topWeightLb`.
    static func latestUsableTopWeightLb(
        exerciseId: UUID,
        completedSessions: [WorkoutSession],
        currentSession: WorkoutSession? = nil
    ) -> Double? {
        recentSnapshots(
            exerciseId: exerciseId,
            completedSessions: completedSessions,
            currentSession: currentSession
        )
        .first(where: { !$0.workingSets.isEmpty })?
        .topWeightLb
    }

    static func snapshot(for exerciseId: UUID, in session: WorkoutSession) -> ExerciseSessionSnapshot? {
        let matchingLogs = session.exerciseLogs.filter { logMatches($0, exerciseId: exerciseId) }
        guard !matchingLogs.isEmpty else { return nil }
        let sets = matchingLogs.flatMap(\.loggedSets)
        guard !sets.isEmpty else { return nil }
        let date = session.endTime ?? session.startTime
        return ExerciseSessionSnapshot.fromLoggedSets(date: date, sets: sets)
    }

    static func logMatches(_ log: ExerciseLog, exerciseId: UUID) -> Bool {
        if log.workoutExercise.exerciseId == exerciseId { return true }
        if log.workoutExercise.snapshot?.exerciseId == exerciseId { return true }
        return false
    }

    static func makeInput(
        exercise: Exercise,
        recommendedReps: String,
        completedSessions: [WorkoutSession],
        currentSession: WorkoutSession?,
        readiness: ReadinessScore?,
        readinessAdjustment: ReadinessDailyPlanAdjustment?,
        blockContext: BlockContext?,
        displayUnit: WeightDisplayUnit,
        now: Date
    ) -> AdaptiveOverloadInput {
        AdaptiveOverloadInput(
            exercise: exercise,
            targetRepRange: AdaptiveOverloadInput.parseTargetRepRange(
                recommendedReps,
                exerciseRole: exercise.exerciseRole
            ),
            recentSessions: recentSnapshots(
                exerciseId: exercise.id,
                completedSessions: completedSessions,
                currentSession: currentSession
            ),
            readiness: readiness,
            readinessAdjustment: readinessAdjustment,
            blockContext: blockContext,
            displayUnit: displayUnit,
            now: now
        )
    }
}

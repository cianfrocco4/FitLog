//
//  InSessionCoachSessionMutator.swift
//  FitLog
//
//  Pure live-session mutations for confirmed in-session Coach Apply cards.
//  Logged sets stay intact on target changes. Rest timers are not started here.
//

import Foundation

enum InSessionCoachSessionMutator {
    static func remainingSetCount(for log: ExerciseLog) -> Int {
        max(0, log.workoutExercise.recommendedSets - log.workingSetCount)
    }

    static func liveContext(
        session: WorkoutSession,
        exerciseIndex: Int,
        catalog: [Exercise],
        displayUnit: WeightDisplayUnit,
        displayName: String
    ) -> InSessionCoachLiveContext? {
        guard session.exerciseLogs.indices.contains(exerciseIndex) else { return nil }
        let log = session.exerciseLogs[exerciseIndex]
        let exerciseId = log.workoutExercise.exerciseId
        let exercise = exerciseId.flatMap { id in catalog.first(where: { $0.id == id }) }
        let upcoming = log.prefilledSetForUpcomingLog()
        let lastWorking = log.loggedSets.last(where: { $0.setType != .warmup && $0.reps > 0 })
        let targetWeight = upcoming?.weight ?? lastWorking?.weight
        let targetReps = upcoming?.reps ?? lastWorking?.reps ?? parsedReps(log.workoutExercise.recommendedReps)
        return InSessionCoachLiveContext(
            exerciseIndex: exerciseIndex,
            exerciseId: exerciseId,
            exerciseName: displayName,
            equipmentLabel: exercise.map { equipmentLabel(for: $0) } ?? "equipment",
            displayUnit: displayUnit,
            remainingSetCount: remainingSetCount(for: log),
            recommendedSets: log.workoutExercise.recommendedSets,
            workingSetCount: log.workingSetCount,
            currentTargetWeightLb: targetWeight,
            currentTargetReps: targetReps,
            recommendedReps: log.workoutExercise.recommendedReps,
            defaultRestTime: log.workoutExercise.defaultRestTime
        )
    }

    @discardableResult
    static func apply(
        _ action: InSessionCoachValidatedAction,
        to session: inout WorkoutSession,
        exerciseIndex: Int
    ) -> Bool {
        guard session.exerciseLogs.indices.contains(exerciseIndex) else { return false }
        switch action.kind {
        case .swapExercise:
            guard let exercise = action.swapExercise else { return false }
            return swapCurrentExercise(
                to: exercise,
                remainingSetCount: action.remainingSetCount,
                recommendedReps: action.targetReps,
                in: &session,
                exerciseIndex: exerciseIndex
            )
        case .adjustTarget:
            return adjustUpcomingTargets(
                weightLb: action.targetWeightLb,
                reps: action.targetReps,
                in: &session,
                exerciseIndex: exerciseIndex
            )
        case .addWarmupSets:
            return addWarmupSets(
                action.warmupSets,
                in: &session,
                exerciseIndex: exerciseIndex
            )
        }
    }

    @discardableResult
    static func swapCurrentExercise(
        to exercise: Exercise,
        remainingSetCount: Int,
        recommendedReps: Int?,
        in session: inout WorkoutSession,
        exerciseIndex: Int
    ) -> Bool {
        guard session.exerciseLogs.indices.contains(exerciseIndex) else { return false }
        let snap = ExerciseSnapshot(from: exercise)
        let workoutExerciseId = session.exerciseLogs[exerciseIndex].workoutExercise.id
        let priorExerciseId = session.exerciseLogs[exerciseIndex].workoutExercise.exerciseId

        if let workoutIndex = session.workout.exercises.firstIndex(where: { $0.id == workoutExerciseId }) {
            var workoutExercise = session.workout.exercises[workoutIndex]
            if let priorExerciseId, priorExerciseId != snap.exerciseId {
                session.activeExerciseIds.removeAll { $0 == priorExerciseId }
                session.completedExerciseIds.removeAll { $0 == priorExerciseId }
            }
            workoutExercise.resolution = .concrete(snap)
            workoutExercise.recommendedSets = preservedRecommendedSets(
                remainingSetCount: remainingSetCount,
                current: workoutExercise.recommendedSets
            )
            if let recommendedReps {
                workoutExercise.recommendedReps = "\(recommendedReps)"
            }
            session.workout.exercises[workoutIndex] = workoutExercise
        }

        var logExercise = session.exerciseLogs[exerciseIndex].workoutExercise
        logExercise.resolution = .concrete(snap)
        logExercise.recommendedSets = preservedRecommendedSets(
            remainingSetCount: remainingSetCount,
            current: logExercise.recommendedSets
        )
        if let recommendedReps {
            logExercise.recommendedReps = "\(recommendedReps)"
        }
        session.exerciseLogs[exerciseIndex].workoutExercise = logExercise
        session.exerciseLogs[exerciseIndex].isUnilateral = exercise.isUnilateral
        if !exercise.isUnilateral {
            UnilateralLogging.stripSidePayloads(from: &session.exerciseLogs[exerciseIndex])
        }
        session.exerciseLogs[exerciseIndex].loggedSets = []
        session.exerciseLogs[exerciseIndex].prefilledSets = []
        session.exerciseLogs[exerciseIndex].prefilledSetCursor = 0

        if let exerciseId = session.exerciseLogs[exerciseIndex].workoutExercise.exerciseId {
            session.activeExerciseIds = ActiveExerciseRound.makingPrimary(
                exerciseId,
                in: session.activeExerciseIds.filter { $0 != priorExerciseId }
            )
        }
        return true
    }

    @discardableResult
    static func adjustUpcomingTargets(
        weightLb: Double?,
        reps: Int?,
        in session: inout WorkoutSession,
        exerciseIndex: Int
    ) -> Bool {
        guard session.exerciseLogs.indices.contains(exerciseIndex) else { return false }
        guard weightLb != nil || reps != nil else { return false }

        var log = session.exerciseLogs[exerciseIndex]
        let remaining = max(remainingSetCount(for: log), 1)
        let resolvedWeight = weightLb
            ?? log.prefilledSetForUpcomingLog()?.weight
            ?? log.loggedSets.last(where: { $0.setType != .warmup })?.weight
            ?? 0
        let resolvedReps = reps
            ?? log.prefilledSetForUpcomingLog()?.reps
            ?? log.loggedSets.last(where: { $0.reps > 0 })?.reps
            ?? parsedReps(log.workoutExercise.recommendedReps)
            ?? 8
        guard (InSessionCoachBounds.minReps...InSessionCoachBounds.maxReps).contains(resolvedReps) else { return false }

        if let reps {
            log.workoutExercise.recommendedReps = "\(reps)"
            if let workoutIndex = session.workout.exercises.firstIndex(where: { $0.id == log.workoutExercise.id }) {
                session.workout.exercises[workoutIndex].recommendedReps = "\(reps)"
            }
        }

        let rest = log.workoutExercise.defaultRestTime
        log.prefilledSets = (0..<remaining).map { _ in
            LoggedSet(
                id: UUID(),
                weight: resolvedWeight,
                reps: resolvedReps,
                restTime: rest,
                timestamp: Date(),
                setType: .working
            )
        }
        log.prefilledSetCursor = 0
        session.exerciseLogs[exerciseIndex] = log
        return true
    }

    @discardableResult
    static func addWarmupSets(
        _ sets: [WarmupSetPrescription],
        in session: inout WorkoutSession,
        exerciseIndex: Int
    ) -> Bool {
        guard session.exerciseLogs.indices.contains(exerciseIndex), !sets.isEmpty else { return false }
        let inserted: [LoggedSet] = sets.map { prescription in
            LoggedSet(
                id: UUID(),
                weight: prescription.weightLb,
                reps: prescription.reps,
                restTime: 60,
                timestamp: Date(),
                setType: .warmup
            )
        }
        session.exerciseLogs[exerciseIndex].loggedSets.insert(contentsOf: inserted, at: 0)
        if session.activeExerciseIds.isEmpty,
           let exerciseId = session.exerciseLogs[exerciseIndex].workoutExercise.exerciseId {
            session.activeExerciseIds = [exerciseId]
        }
        return true
    }

    private static func preservedRecommendedSets(remainingSetCount: Int, current: Int) -> Int {
        if remainingSetCount > 0 { return remainingSetCount }
        return max(current, 1)
    }

    private static func parsedReps(_ raw: String) -> Int? {
        let digits = raw.split(whereSeparator: { !$0.isNumber })
        guard let first = digits.first else { return nil }
        return Int(first)
    }

    private static func equipmentLabel(for exercise: Exercise) -> String {
        let name = exercise.name.lowercased()
        if name.contains("dumbbell") { return "dumbbell" }
        if name.contains("barbell") { return "barbell" }
        if name.contains("cable") { return "cable" }
        if name.contains("machine") { return "machine" }
        if name.contains("kettlebell") { return "kettlebell" }
        if name.contains("band") { return "band" }
        return "bodyweight or free weight"
    }
}

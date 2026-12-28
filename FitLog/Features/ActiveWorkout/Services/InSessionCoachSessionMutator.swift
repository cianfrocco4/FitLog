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
        let upcomingWorking = upcomingWorkingPrefill(for: log)
        let lastWorking = log.loggedSets.last(where: { $0.setType != .warmup && $0.reps > 0 })
        let targetWeight = upcomingWorking?.weight ?? lastWorking?.weight
        let targetReps = upcomingWorking?.reps ?? lastWorking?.reps ?? parsedReps(log.workoutExercise.recommendedReps)
        let occupiedExerciseIds = Set(
            session.exerciseLogs.enumerated().compactMap { index, other in
                index == exerciseIndex ? nil : other.workoutExercise.exerciseId
            }
        )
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
            defaultRestTime: log.workoutExercise.defaultRestTime,
            occupiedExerciseIds: occupiedExerciseIds
        )
    }

    @discardableResult
    static func apply(
        _ action: InSessionCoachValidatedAction,
        to session: inout WorkoutSession,
        exerciseIndex: Int,
        allowClearingLoggedSets: Bool = false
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
                exerciseIndex: exerciseIndex,
                allowClearingLoggedSets: allowClearingLoggedSets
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
        exerciseIndex: Int,
        allowClearingLoggedSets: Bool = false
    ) -> Bool {
        guard session.exerciseLogs.indices.contains(exerciseIndex) else { return false }
        if !session.exerciseLogs[exerciseIndex].loggedSets.isEmpty, !allowClearingLoggedSets {
            return false
        }
        let snap = ExerciseSnapshot(from: exercise)
        let workoutExerciseId = session.exerciseLogs[exerciseIndex].workoutExercise.id
        let priorExerciseId = session.exerciseLogs[exerciseIndex].workoutExercise.exerciseId
        let targetAlreadyInSession = session.exerciseLogs.enumerated().contains { index, log in
            index != exerciseIndex && log.workoutExercise.exerciseId == snap.exerciseId
        }
        guard !targetAlreadyInSession else { return false }

        if let priorExerciseId, priorExerciseId != snap.exerciseId {
            replaceActiveExerciseId(priorExerciseId, with: snap.exerciseId, in: &session)
            session.completedExerciseIds.removeAll { $0 == priorExerciseId }
        }

        if let workoutIndex = session.workout.exercises.firstIndex(where: { $0.id == workoutExerciseId }) {
            var workoutExercise = session.workout.exercises[workoutIndex]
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
        let remaining = remainingSetCount(for: log)
        guard remaining > 0 else { return false }
        let upcomingWorking = upcomingWorkingPrefill(for: log)
        let lastWorking = log.loggedSets.last(where: { $0.setType != .warmup && $0.reps > 0 })
        let resolvedWeight = weightLb
            ?? upcomingWorking?.weight
            ?? lastWorking?.weight
            ?? 0
        let resolvedReps = reps
            ?? upcomingWorking?.reps
            ?? lastWorking?.reps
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
        var log = session.exerciseLogs[exerciseIndex]
        if WarmupWorkingWeightResolver.leadingWarmupCount(in: log) > 0 {
            var remaining = log.loggedSets
            while remaining.first?.setType == .warmup {
                remaining.removeFirst()
            }
            log.loggedSets = remaining
        }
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
        log.loggedSets.insert(contentsOf: inserted, at: 0)
        advancePrefillCursorPastWarmupTemplates(&log)
        session.exerciseLogs[exerciseIndex] = log
        if session.activeExerciseIds.isEmpty,
           let exerciseId = session.exerciseLogs[exerciseIndex].workoutExercise.exerciseId {
            session.activeExerciseIds = [exerciseId]
        }
        return true
    }

    static func upcomingWorkingPrefill(for log: ExerciseLog) -> LoggedSet? {
        guard log.prefilledSets.indices.contains(log.prefilledSetCursor) else { return nil }
        return log.prefilledSets[log.prefilledSetCursor...].first {
            $0.setType != .warmup && $0.reps > 0
        }
    }

    /// True when the draft still holds a warm-up template that this Apply skipped.
    static func draftMatchesSkippedWarmupTemplate(
        for log: ExerciseLog,
        cursorBeforeApply: Int,
        weightLb: Double,
        reps: Int
    ) -> Bool {
        guard reps > 0, cursorBeforeApply < log.prefilledSetCursor else { return false }
        let start = max(0, cursorBeforeApply)
        let end = min(log.prefilledSetCursor, log.prefilledSets.count)
        guard start < end else { return false }
        return log.prefilledSets[start..<end].contains { template in
            template.setType == .warmup
                && template.reps == reps
                && abs(template.weight - weightLb) < 0.05
        }
    }

    /// Working-set draft after a Coach Apply. Never copies a warm-up load.
    /// A warm-up Apply keeps the previous working draft when the session has no working target.
    static func workingDraftAfterApply(
        for log: ExerciseLog,
        previousWorkingWeightLb: Double? = nil,
        previousWorkingReps: Int? = nil,
        preservePreviousWorkingDraft: Bool = false
    ) -> (weightLb: Double, reps: Int) {
        if let upcoming = upcomingWorkingPrefill(for: log) {
            return (upcoming.weight, upcoming.reps)
        }
        if let lastWorking = log.loggedSets.last(where: { $0.setType != .warmup && $0.reps > 0 }) {
            return (lastWorking.weight, lastWorking.reps)
        }
        if preservePreviousWorkingDraft,
           let previousWorkingReps,
           previousWorkingReps > 0 {
            return (previousWorkingWeightLb ?? 0, previousWorkingReps)
        }
        let reps = parsedReps(log.workoutExercise.recommendedReps) ?? 8
        return (0, reps)
    }

    private static func advancePrefillCursorPastWarmupTemplates(_ log: inout ExerciseLog) {
        while log.prefilledSets.indices.contains(log.prefilledSetCursor),
              log.prefilledSets[log.prefilledSetCursor].setType == .warmup {
            log.prefilledSetCursor += 1
        }
    }

    /// Replaces `prior` in the active round without inserting a second copy of `next`.
    private static func replaceActiveExerciseId(
        _ prior: UUID,
        with next: UUID,
        in session: inout WorkoutSession
    ) {
        guard let activeIndex = session.activeExerciseIds.firstIndex(of: prior) else { return }
        if session.activeExerciseIds.contains(next) {
            let priorWasPrimary = activeIndex == 0
            session.activeExerciseIds.remove(at: activeIndex)
            if priorWasPrimary {
                session.activeExerciseIds = ActiveExerciseRound.makingPrimary(
                    next,
                    in: session.activeExerciseIds
                )
            }
            if session.activeExerciseIds.isEmpty {
                session.activeExerciseIds = [next]
            }
        } else {
            session.activeExerciseIds[activeIndex] = next
        }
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

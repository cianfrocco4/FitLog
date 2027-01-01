import CarbideWatchSync
import Foundation

extension CurrentWorkoutSessionViewModel: WatchWorkoutSessionAdapter {
    func makeWatchWorkoutSnapshot(weightUnit: WatchWeightUnit) -> WatchWorkoutSnapshot {
        guard isInProgress, let session = currentSession else {
            return .inactive
        }
        guard let exerciseIndex = watchPrimaryExerciseLogIndex(),
              session.exerciseLogs.indices.contains(exerciseIndex)
        else {
            return WatchWorkoutSnapshot(
                workoutId: session.id,
                exerciseId: WatchWorkoutSnapshot.inactive.exerciseId,
                exerciseName: session.workout.name,
                setIndex: 0,
                totalSets: 0,
                prefillWeight: 0,
                prefillReps: 0,
                weightUnit: weightUnit,
                restEndsAt: restEndsAt,
                isActive: true
            )
        }

        let log = session.exerciseLogs[exerciseIndex]
        let exerciseId = log.workoutExercise.exerciseId ?? WatchWorkoutSnapshot.inactive.exerciseId
        let upcoming = log.prefilledSetForUpcomingLog() ?? log.loggedSets.last
        let storedWeight = upcoming?.weight ?? 0
        let displayWeight = watchDisplayWeight(storedPounds: storedWeight, unit: weightUnit)
        let reps = upcoming?.reps ?? watchRecommendedReps(log.workoutExercise.recommendedReps)
        let loggedCount = log.loggedSets.count
        let totalSets = max(log.workoutExercise.recommendedSets, loggedCount + 1)

        return WatchWorkoutSnapshot(
            workoutId: session.id,
            exerciseId: exerciseId,
            exerciseName: dataManager.displayName(for: log.workoutExercise),
            setIndex: loggedCount + 1,
            totalSets: totalSets,
            prefillWeight: displayWeight,
            prefillReps: max(reps, 0),
            weightUnit: weightUnit,
            restEndsAt: restEndsAt,
            isActive: true
        )
    }

    func applyWatchLogSet(
        exerciseIndex: Int,
        weight: Double,
        reps: Int,
        restTime: Int
    ) -> Bool {
        logSet(
            exerciseIndex: exerciseIndex,
            weight: weight,
            reps: reps,
            restTime: restTime
        )
    }

    func watchExerciseIndex(for exerciseId: UUID) -> Int? {
        currentSession?.exerciseLogs.firstIndex { $0.workoutExercise.exerciseId == exerciseId }
    }

    func watchDefaultRestSeconds(exerciseIndex: Int) -> Int {
        guard let session = currentSession, session.exerciseLogs.indices.contains(exerciseIndex) else {
            return 90
        }
        let log = session.exerciseLogs[exerciseIndex]
        return log.sessionRestOverrideSeconds ?? log.workoutExercise.defaultRestTime
    }

    func watchStoredPounds(displayWeight: Double, unit: WatchWeightUnit) -> Double {
        switch unit {
        case .lb:
            return displayWeight
        case .kg:
            return WeightStoreConversion.storedPounds(displayValue: displayWeight, unit: .kilograms)
        }
    }

    private func watchPrimaryExerciseLogIndex() -> Int? {
        guard let session = currentSession else { return nil }
        if let activeId = session.activeExerciseIds.first {
            return session.exerciseLogs.firstIndex { $0.workoutExercise.exerciseId == activeId }
        }
        return session.exerciseLogs.firstIndex { !$0.workoutExercise.isSlotPlaceholder }
    }

    private func watchDisplayWeight(storedPounds: Double, unit: WatchWeightUnit) -> Double {
        switch unit {
        case .lb:
            return storedPounds
        case .kg:
            return WeightStoreConversion.displayValue(storedPounds: storedPounds, unit: .kilograms)
        }
    }

    private func watchRecommendedReps(_ raw: String) -> Int {
        let digits = raw.split(whereSeparator: { !$0.isNumber })
        if let first = digits.first, let value = Int(first) {
            return value
        }
        return 8
    }
}

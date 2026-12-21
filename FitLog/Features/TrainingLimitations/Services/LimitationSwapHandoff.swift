//
//  LimitationSwapHandoff.swift
//  FitLog
//
//  Resolves a flagged planned exercise onto the in-progress session without
//  mutating the workout. Swap still requires the existing confirmation flow.
//

import Foundation

@MainActor
enum LimitationSwapHandoff {
    static func sessionIndex(
        for item: FlaggedPlannedExercise,
        logs: [ExerciseLog],
        dataVM: DataManager
    ) -> Int? {
        if let exerciseId = item.exerciseId {
            let matches = logs.enumerated().filter { $0.element.workoutExercise.exerciseId == exerciseId }
            guard item.occurrenceIndex < matches.count else { return nil }
            return matches[item.occurrenceIndex].offset
        }
        let named = logs.enumerated().filter {
            dataVM.displayName(for: $0.element.workoutExercise) == item.name
        }
        guard item.occurrenceIndex < named.count else { return nil }
        return named[item.occurrenceIndex].offset
    }

    static func unavailableSwapMessage(
        for item: FlaggedPlannedExercise,
        currentVM: CurrentWorkoutSessionViewModel,
        dataVM: DataManager,
        plannedWorkout: Workout?,
        planRef: WorkoutPlanRef?
    ) -> String {
        guard currentVM.isInProgress else {
            return "Start this workout to swap"
        }
        guard isPlannedWorkoutActive(
            plannedWorkout: plannedWorkout,
            planRef: planRef,
            currentVM: currentVM,
            dataVM: dataVM
        ), let logs = currentVM.currentSession?.exerciseLogs else {
            return "Finish the current workout to swap today's plan"
        }
        let stillPresent: Bool = {
            if let exerciseId = item.exerciseId {
                return logs.contains { $0.workoutExercise.exerciseId == exerciseId }
            }
            return logs.contains { dataVM.displayName(for: $0.workoutExercise) == item.name }
        }()
        if stillPresent {
            return "That planned row is no longer in the current workout"
        }
        return "This exercise is not in the current workout"
    }

    static func canOpenSwap(
        for item: FlaggedPlannedExercise,
        currentVM: CurrentWorkoutSessionViewModel,
        dataVM: DataManager,
        plannedWorkout: Workout?,
        planRef: WorkoutPlanRef?
    ) -> Bool {
        guard item.mode == .avoid,
              currentVM.isInProgress,
              isPlannedWorkoutActive(
                plannedWorkout: plannedWorkout,
                planRef: planRef,
                currentVM: currentVM,
                dataVM: dataVM
              ),
              let logs = currentVM.currentSession?.exerciseLogs
        else { return false }
        return sessionIndex(for: item, logs: logs, dataVM: dataVM) != nil
    }

    static func requestSwap(
        for item: FlaggedPlannedExercise,
        currentVM: CurrentWorkoutSessionViewModel,
        dataVM: DataManager,
        plannedWorkout: Workout?,
        planRef: WorkoutPlanRef?,
        openWorkoutSheet: (() -> Void)?
    ) -> Bool {
        guard canOpenSwap(
            for: item,
            currentVM: currentVM,
            dataVM: dataVM,
            plannedWorkout: plannedWorkout,
            planRef: planRef
        ),
              let logs = currentVM.currentSession?.exerciseLogs,
              let index = sessionIndex(for: item, logs: logs, dataVM: dataVM)
        else { return false }
        currentVM.pendingSwapExerciseIndex = index
        openWorkoutSheet?()
        return true
    }

    static func isPlannedWorkoutActive(
        plannedWorkout: Workout?,
        planRef: WorkoutPlanRef?,
        currentVM: CurrentWorkoutSessionViewModel,
        dataVM: DataManager
    ) -> Bool {
        guard let plannedWorkout else { return false }
        let sessionWorkout = plannedWorkout.hasFlexibleSlots
            ? dataVM.sessionInstance(from: plannedWorkout)
            : plannedWorkout
        return currentVM.isActiveSessionMatching(workout: sessionWorkout, planRef: planRef)
    }
}

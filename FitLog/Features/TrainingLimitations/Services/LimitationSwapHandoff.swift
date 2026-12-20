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
            if item.occurrenceIndex < matches.count {
                return matches[item.occurrenceIndex].offset
            }
            if let first = matches.first {
                return first.offset
            }
        }
        let named = logs.enumerated().filter {
            dataVM.displayName(for: $0.element.workoutExercise) == item.name
        }
        if item.occurrenceIndex < named.count {
            return named[item.occurrenceIndex].offset
        }
        return named.first?.offset
    }

    static func canOpenSwap(
        for item: FlaggedPlannedExercise,
        currentVM: CurrentWorkoutSessionViewModel,
        dataVM: DataManager
    ) -> Bool {
        guard item.mode == .avoid,
              currentVM.isInProgress,
              let logs = currentVM.currentSession?.exerciseLogs
        else { return false }
        return sessionIndex(for: item, logs: logs, dataVM: dataVM) != nil
    }

    static func requestSwap(
        for item: FlaggedPlannedExercise,
        currentVM: CurrentWorkoutSessionViewModel,
        dataVM: DataManager,
        openWorkoutSheet: (() -> Void)?
    ) -> Bool {
        guard let logs = currentVM.currentSession?.exerciseLogs,
              let index = sessionIndex(for: item, logs: logs, dataVM: dataVM)
        else { return false }
        currentVM.pendingSwapExerciseIndex = index
        openWorkoutSheet?()
        return true
    }
}

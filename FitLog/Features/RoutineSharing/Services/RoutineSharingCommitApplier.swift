//
//  RoutineSharingCommitApplier.swift
//  FitLog
//
//  Applies a confirmed import plan to in-memory collections. Callers persist.
//

import Foundation

enum RoutineSharingCommitApplier {
    static func apply(
        _ plan: RoutineSharingCommitPlan,
        workouts: inout [Workout],
        exercises: inout [Exercise]
    ) {
        for exercise in plan.customExercises {
            if exercises.contains(where: { $0.id == exercise.id }) { continue }
            if exercises.contains(where: {
                ExerciseNameResolution.normalizationKey($0.name)
                    == ExerciseNameResolution.normalizationKey(exercise.name)
            }) {
                continue
            }
            exercises.append(exercise)
        }
        for workout in plan.workouts {
            if workouts.contains(where: { $0.id == workout.id }) { continue }
            workouts.append(workout)
        }
    }

    static func programState(from plan: RoutineSharingCommitPlan, anchorDate: Date = Date()) -> DynamicProgramState? {
        guard let program = plan.program else { return nil }
        return DynamicProgramState(
            program: program,
            anchorDate: Calendar.current.startOfDay(for: anchorDate),
            materializedTemplateWorkoutIds: plan.materializedTemplateWorkoutIds
        )
    }
}

//
//  EaseBackInRampMatcher.swift
//  FitLog
//
//  Matches previously flagged exercises for an active Ease back in ramp.
//

import Foundation

enum EaseBackInRampMatcher {
    static func matchingRamp(
        exercise: Exercise,
        displayName: String? = nil,
        ramps: [EaseBackInRamp],
        loggedSide: ExerciseSide? = nil,
        isUnilateral: Bool? = nil
    ) -> EaseBackInRamp? {
        ramps.first { ramp in
            guard ramp.isActive else { return false }
            return LimitationExerciseMatcher.warns(
                exercise: exercise,
                displayName: displayName,
                limitations: [ramp.snapshot.matchingLimitation()],
                loggedSide: loggedSide,
                isUnilateral: isUnilateral
            )
        }
    }

    static func sessionTouchesRamp(
        _ session: WorkoutSession,
        ramp: EaseBackInRamp,
        library: [Exercise],
        displayName: (Exercise) -> String = { $0.name }
    ) -> Bool {
        let limitation = ramp.snapshot.matchingLimitation()
        for log in session.exerciseLogs {
            guard let exercise = resolvedExercise(for: log, library: library) else { continue }
            if LimitationExerciseMatcher.warns(
                exercise: exercise,
                displayName: displayName(exercise),
                limitations: [limitation],
                isUnilateral: log.isUnilateral || exercise.isUnilateral
            ) {
                return true
            }
        }
        return false
    }

    static func resolvedExercise(for log: ExerciseLog, library: [Exercise]) -> Exercise? {
        let exerciseID = log.workoutExercise.exerciseId ?? log.workoutExercise.snapshot?.exerciseId
        if let exerciseID, let match = library.first(where: { $0.id == exerciseID }) {
            return match
        }
        if let snapshot = log.workoutExercise.snapshot {
            return Exercise(
                id: snapshot.exerciseId,
                name: snapshot.nameAtTimeOfLog,
                description: "",
                targetedMuscles: []
            )
        }
        return nil
    }
}

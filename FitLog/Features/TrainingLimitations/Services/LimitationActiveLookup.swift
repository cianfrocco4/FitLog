//
//  LimitationActiveLookup.swift
//  FitLog
//
//  Reads active saved limitations without mutating templates or logged workouts.
//

import Foundation

enum LimitationActiveLookup {
    static func active(
        from store: any LimitationStoring = UserDefaultsLimitationStore()
    ) -> [TrainingLimitation] {
        store.loadEnvelope().limitations.filter { $0.status == .active }
    }

    static func match(
        exercise: Exercise?,
        displayName: String?,
        limitations: [TrainingLimitation],
        loggedSide: ExerciseSide? = nil,
        isUnilateral: Bool? = nil
    ) -> LimitationMatch {
        guard let exercise else { return .none }
        return LimitationExerciseMatcher.match(
            exercise: exercise,
            displayName: displayName,
            limitations: limitations,
            loggedSide: loggedSide,
            isUnilateral: isUnilateral
        )
    }

    static func isAvoid(_ match: LimitationMatch) -> Bool {
        if case .avoid = match { return true }
        return false
    }

    static func isConstrained(_ match: LimitationMatch) -> Bool {
        switch match {
        case .none: return false
        case .avoid, .modifyCapLoad: return true
        }
    }
}

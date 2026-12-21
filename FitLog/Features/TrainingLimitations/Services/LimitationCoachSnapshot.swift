//
//  LimitationCoachSnapshot.swift
//  FitLog
//
//  Appends the saved-limitations preference block to Coach snapshots.
//

import Foundation

enum LimitationCoachSnapshot {
    static func activeLimitations(
        store: any LimitationStoring = UserDefaultsLimitationStore()
    ) -> [TrainingLimitation] {
        LimitationActiveLookup.active(from: store)
    }

    static func flaggedToday(
        workout: Workout?,
        limitations: [TrainingLimitation],
        displayName: (WorkoutExercise) -> String,
        resolveExercise: (WorkoutExercise) -> Exercise?
    ) -> [(name: String, mode: LimitationMode)] {
        guard !limitations.isEmpty, let workout else { return [] }
        return workout.exercises.compactMap { row in
            let name = displayName(row)
            guard let exercise = resolveExercise(row) else { return nil }
            switch LimitationExerciseMatcher.match(
                exercise: exercise,
                displayName: name,
                limitations: limitations
            ) {
            case .none:
                return nil
            case .avoid:
                return (name, .avoid)
            case .modifyCapLoad:
                return (name, .modifyCapLoad)
            }
        }
    }

    static func appendingBlock(
        to snapshot: String,
        flaggedToday: [(name: String, mode: LimitationMode)],
        store: any LimitationStoring = UserDefaultsLimitationStore()
    ) -> String {
        let block = LimitationPromptBlock.build(
            active: activeLimitations(store: store),
            flaggedToday: flaggedToday
        )
        guard !block.isEmpty else { return snapshot }
        if snapshot.isEmpty { return block }
        return snapshot + "\n\n" + block
    }

    static func programPromptAddendum(
        store: any LimitationStoring = UserDefaultsLimitationStore()
    ) -> String {
        let block = LimitationPromptBlock.build(active: activeLimitations(store: store))
        guard !block.isEmpty else { return "" }
        return "\n\n" + block + "\n" + LimitationPromptBlock.guardrailInstruction
    }
}

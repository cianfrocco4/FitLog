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

    @MainActor
    static func flaggedToday(
        dataVM: DataManager,
        limitations: [TrainingLimitation],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [(name: String, mode: LimitationMode)] {
        guard !limitations.isEmpty else { return [] }
        guard let workout = todaysWorkout(dataVM: dataVM, now: now, calendar: calendar) else { return [] }
        return workout.exercises.compactMap { row in
            let name = dataVM.displayName(for: row)
            guard let exercise = resolvedExercise(row, dataVM: dataVM) else { return nil }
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

    @MainActor
    static func appendingBlock(
        to snapshot: String,
        dataVM: DataManager,
        store: any LimitationStoring = UserDefaultsLimitationStore()
    ) -> String {
        let active = activeLimitations(store: store)
        let block = LimitationPromptBlock.build(
            active: active,
            flaggedToday: flaggedToday(dataVM: dataVM, limitations: active)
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

    @MainActor
    private static func todaysWorkout(
        dataVM: DataManager,
        now: Date,
        calendar: Calendar
    ) -> Workout? {
        let resolved = TrainingScheduleEngine(calendar: calendar).resolve(
            date: now,
            program: dataVM.trainingProgram
        )
        guard case .workout(let ref) = resolved else { return nil }
        return dataVM.workout(id: ref.libraryWorkoutId)
    }

    @MainActor
    private static func resolvedExercise(_ row: WorkoutExercise, dataVM: DataManager) -> Exercise? {
        if let snapshot = row.snapshot {
            return dataVM.resolveExercise(for: snapshot)
        }
        if let exerciseId = row.exerciseId {
            return dataVM.globalExercises.first { $0.id == exerciseId }
        }
        return nil
    }
}

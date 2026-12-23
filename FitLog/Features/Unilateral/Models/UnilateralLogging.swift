//
//  UnilateralLogging.swift
//  FitLog
//
//  Session helpers for stamping, formatting, and looking up unilateral work.
//  Domain logic stays out of the persistence facade.
//

import Foundation

enum UnilateralLogging {
    /// Library flag, or a session override already stored on the log.
    static func isUnilateral(
        log: ExerciseLog,
        exercises: [Exercise]
    ) -> Bool {
        if log.isUnilateral { return true }
        guard let exerciseId = log.workoutExercise.exerciseId else { return false }
        return exercises.first(where: { $0.id == exerciseId })?.isUnilateral ?? false
    }

    static func libraryFlag(exerciseId: UUID?, exercises: [Exercise]) -> Bool {
        guard let exerciseId else { return false }
        return exercises.first(where: { $0.id == exerciseId })?.isUnilateral ?? false
    }

    static func stampedLog(
        workoutExercise: WorkoutExercise,
        exercises: [Exercise],
        notes: String = "",
        sessionRestOverrideSeconds: Int? = nil,
        prefilledSets: [LoggedSet] = [],
        prefilledSetCursor: Int = 0,
        supersetTag: ExerciseSupersetTag? = nil
    ) -> ExerciseLog {
        ExerciseLog(
            id: UUID(),
            workoutExercise: workoutExercise,
            loggedSets: [],
            notes: notes,
            sessionRestOverrideSeconds: sessionRestOverrideSeconds,
            prefilledSets: prefilledSets,
            prefilledSetCursor: prefilledSetCursor,
            supersetTag: supersetTag,
            isUnilateral: libraryFlag(exerciseId: workoutExercise.exerciseId, exercises: exercises)
        )
    }

    /// Compact `L 40×10 · R 35×9` label in the user's display unit.
    static func compactLabel(
        for entry: UnilateralSetEntry?,
        unit: WeightDisplayUnit
    ) -> String {
        guard let entry, entry.hasAnyWork else { return PreviousSetColumnLookup.emptyPlaceholder }
        let left = sideCompact(weight: entry.leftWeight, reps: entry.leftReps, unit: unit)
        let right = sideCompact(weight: entry.rightWeight, reps: entry.rightReps, unit: unit)
        return "L \(left) · R \(right)"
    }

    static func historySummary(
        for entry: UnilateralSetEntry,
        unit: WeightDisplayUnit
    ) -> String {
        let unitLabel = unit.shortLabel
        func side(_ label: String, weight: Double, reps: Int) -> String {
            let display = WeightStoreConversion.displayValue(storedPounds: weight, unit: unit)
            let w = WeightStoreConversion.formatDisplay(display)
            let rw = reps == 1 ? "rep" : "reps"
            return "\(label) \(w) \(unitLabel) × \(reps) \(rw)"
        }
        return "\(side("L", weight: entry.leftWeight, reps: entry.leftReps)) · \(side("R", weight: entry.rightWeight, reps: entry.rightReps))"
    }

    static func applyRepresentativeLoad(to set: inout LoggedSet, entry: UnilateralSetEntry) {
        set.unilateral = entry
        set.weight = entry.representativeWeight
        set.reps = entry.representativeReps
    }

    /// Drop leftover L/R payloads after a log is marked bilateral.
    static func stripSidePayloads(from log: inout ExerciseLog) {
        for index in log.loggedSets.indices {
            log.loggedSets[index].unilateral = nil
        }
        for index in log.prefilledSets.indices {
            log.prefilledSets[index].unilateral = nil
        }
    }

    private static func sideCompact(weight: Double, reps: Int, unit: WeightDisplayUnit) -> String {
        guard reps > 0 else { return PreviousSetColumnLookup.emptyPlaceholder }
        let display = WeightStoreConversion.displayValue(storedPounds: weight, unit: unit)
        if abs(display) < 0.05 {
            return "BW×\(reps)"
        }
        return "\(WeightStoreConversion.formatDisplay(display))×\(reps)"
    }
}

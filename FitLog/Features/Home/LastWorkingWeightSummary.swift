//
//  LastWorkingWeightSummary.swift
//  FitLog
//
//  Compact "last working weight" copy for Home and library workout rows.
//  Pure lookup and formatting so list rendering can precompute one line per workout
//  instead of scanning session history inside each row.
//

import Foundation

enum LastWorkingWeightSummary {

    /// The lift a workout row summarizes: the first compound strength movement,
    /// or the first strength movement when the workout has no compound.
    struct MainLift: Equatable, Sendable {
        let exerciseId: UUID
        let name: String
    }

    /// Stored loads within this many pounds of zero are bodyweight / reps-only.
    /// Avoids rendering float noise as `0.0 lb`.
    private static let bodyweightTolerancePounds = 0.05

    /// First compound strength lift in workout order, otherwise the first strength lift.
    /// Cardio rows and open slots with no exercise are skipped. Returns nil when the
    /// workout has nothing that can carry a load history.
    static func mainLift(
        in workout: Workout,
        library: [Exercise],
        localNames: [UUID: String] = [:]
    ) -> MainLift? {
        let strengthRows = workout.exercises.filter { row in
            row.exerciseId != nil
                && !CardioWorkoutExerciseHelpers.isCardioLoggingRow(row, exercises: library)
        }
        guard !strengthRows.isEmpty else { return nil }

        let chosen = strengthRows.first { role(of: $0, library: library) == .compound } ?? strengthRows[0]
        guard let exerciseId = chosen.exerciseId else { return nil }
        let name = displayName(for: chosen, library: library, localNames: localNames)
        guard !name.isEmpty else { return nil }
        return MainLift(exerciseId: exerciseId, name: name)
    }

    /// One-line summary for a single working set.
    ///
    /// Examples: `Last: 185 lb × 8 · Bench Press`, `Last: 182.5 lb × 5 · Bench Press`,
    /// `Last: 83.9 kg × 8 · Bench Press`, `Last: BW × 8 · Pull-Up`.
    /// Returns nil for an empty name, non-positive reps, or a non-finite load.
    static func summaryLine(
        weightPounds: Double,
        reps: Int,
        exerciseName: String,
        unit: WeightDisplayUnit
    ) -> String? {
        let name = singleLine(exerciseName)
        guard !name.isEmpty, reps > 0, weightPounds.isFinite else { return nil }

        let load: String
        if abs(weightPounds) < bodyweightTolerancePounds {
            load = "BW × \(reps)"
        } else {
            let display = WeightStoreConversion.displayValue(storedPounds: weightPounds, unit: unit)
            guard display.isFinite else { return nil }
            load = "\(WeightStoreConversion.formatDisplay(display)) \(unit.shortLabel) × \(reps)"
        }
        return "Last: \(load) · \(name)"
    }

    /// Last working set for `workout`'s main lift, formatted for `unit`.
    /// Nil when the workout has no strength lift or that lift has no prior working sets.
    static func summaryLine(
        for workout: Workout,
        sessions: [WorkoutSession],
        library: [Exercise],
        unit: WeightDisplayUnit,
        localNames: [UUID: String] = [:]
    ) -> String? {
        guard let lift = mainLift(in: workout, library: library, localNames: localNames) else { return nil }
        guard let set = workingSet(for: lift.exerciseId, sessions: sessions) else { return nil }
        return summaryLine(
            weightPounds: set.weight,
            reps: set.reps,
            exerciseName: lift.name,
            unit: unit
        )
    }

    /// Precomputed lines keyed by library workout id. Each distinct main-lift id is
    /// resolved with one `ProgressionAdvisor.lastWorkingSets` call, then shared by
    /// every workout that uses that lift. Workouts with no line are absent.
    static func summaryLinesByWorkoutID(
        workouts: [Workout],
        sessions: [WorkoutSession],
        library: [Exercise],
        unit: WeightDisplayUnit,
        localNames: [UUID: String] = [:]
    ) -> [UUID: String] {
        var liftByWorkout: [UUID: MainLift] = [:]
        liftByWorkout.reserveCapacity(workouts.count)
        var exerciseIds = Set<UUID>()
        for workout in workouts {
            guard let lift = mainLift(in: workout, library: library, localNames: localNames) else { continue }
            liftByWorkout[workout.id] = lift
            exerciseIds.insert(lift.exerciseId)
        }
        guard !liftByWorkout.isEmpty else { return [:] }

        var setByExercise: [UUID: LoggedSet] = [:]
        setByExercise.reserveCapacity(exerciseIds.count)
        for exerciseId in exerciseIds {
            if let set = workingSet(for: exerciseId, sessions: sessions) {
                setByExercise[exerciseId] = set
            }
        }

        var lines: [UUID: String] = [:]
        lines.reserveCapacity(liftByWorkout.count)
        for (workoutID, lift) in liftByWorkout {
            guard let set = setByExercise[lift.exerciseId],
                  let line = summaryLine(
                    weightPounds: set.weight,
                    reps: set.reps,
                    exerciseName: lift.name,
                    unit: unit
                  )
            else { continue }
            lines[workoutID] = line
        }
        return lines
    }

    /// The working set `ProgressionAdvisor` treats as "last": the first load-counting
    /// set from the most recent completed session. Warm-ups, failures, timed holds,
    /// and cardio entries are already removed by `lastWorkingSets`.
    private static func workingSet(for exerciseId: UUID, sessions: [WorkoutSession]) -> LoggedSet? {
        ProgressionAdvisor.lastWorkingSets(forExerciseId: exerciseId, from: sessions, limit: 1).first
    }

    private static func role(of row: WorkoutExercise, library: [Exercise]) -> ExerciseRole? {
        if let exerciseId = row.exerciseId,
           let exercise = library.first(where: { $0.id == exerciseId }) {
            return exercise.exerciseRole
        }
        return row.slotBlueprint?.exerciseRole
    }

    private static func displayName(
        for row: WorkoutExercise,
        library: [Exercise],
        localNames: [UUID: String]
    ) -> String {
        switch row.resolution {
        case .concrete(let snapshot):
            return resolvedName(
                exerciseId: snapshot.exerciseId,
                fallback: snapshot.nameAtTimeOfLog,
                library: library,
                localNames: localNames
            )
        case .flexible(let blueprint):
            if let exerciseId = blueprint.defaultExerciseId {
                return resolvedName(
                    exerciseId: exerciseId,
                    fallback: blueprint.label,
                    library: library,
                    localNames: localNames
                )
            }
            return singleLine(blueprint.label)
        }
    }

    private static func resolvedName(
        exerciseId: UUID,
        fallback: String,
        library: [Exercise],
        localNames: [UUID: String]
    ) -> String {
        if let custom = localNames[exerciseId] {
            let trimmed = singleLine(custom)
            if !trimmed.isEmpty { return trimmed }
        }
        if let exercise = library.first(where: { $0.id == exerciseId }) {
            let trimmed = singleLine(exercise.name)
            if !trimmed.isEmpty { return trimmed }
        }
        return singleLine(fallback)
    }

    private static func singleLine(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

//
//  PlanWeeklySetsAggregator.swift
//  FitLog
//
//  Planned weekly sets per canonical muscle group from the active program week.
//  Attribution matches History volume: primary 1.0, each remaining group 0.5.
//

import Foundation

struct PlanWeeklySetsRow: Equatable, Identifiable, Sendable {
    var id: String { group.rawValue }
    var group: CanonicalMuscleGroup
    var name: String
    var sets: Double
    var setsText: String
    var accessibilityLabel: String
}

struct PlanWeeklySetsPresentation: Equatable, Sendable {
    var title: String
    var isEmpty: Bool
    var emptyTitle: String
    var emptyMessage: String
    var rows: [PlanWeeklySetsRow]
    var accessibilityLabel: String

    static let empty = PlanWeeklySetsPresentation(
        title: PlanWeeklySetsAggregator.title,
        isEmpty: true,
        emptyTitle: PlanWeeklySetsAggregator.emptyTitle,
        emptyMessage: PlanWeeklySetsAggregator.emptyMessage,
        rows: [],
        accessibilityLabel: "\(PlanWeeklySetsAggregator.title). \(PlanWeeklySetsAggregator.emptyTitle). \(PlanWeeklySetsAggregator.emptyMessage)"
    )
}

enum PlanWeeklySetsAggregator {
    static let title = "Planned weekly sets"
    static let emptyTitle = "No planned sets yet"
    static let emptyMessage = "Add a program or weekly lineup to see planned sets by muscle group."

    static func presentation(
        weekResolvedDays: [ResolvedScheduleDay],
        workoutsById: [UUID: Workout],
        exercisesById: [UUID: Exercise],
        hasActiveProgram: Bool
    ) -> PlanWeeklySetsPresentation {
        guard hasActiveProgram else { return .empty }

        var totals: [CanonicalMuscleGroup: Double] = [:]
        for group in CanonicalMuscleGroup.allCases {
            totals[group] = 0
        }

        var countedWorkout = false
        for resolved in weekResolvedDays {
            guard case .workout(let ref) = resolved else { continue }
            guard let workout = workoutsById[ref.libraryWorkoutId] else { continue }
            countedWorkout = true
            add(workout: workout, exercisesById: exercisesById, into: &totals)
        }

        let rows = CanonicalMuscleGroup.allCases.compactMap { group -> PlanWeeklySetsRow? in
            let sets = totals[group] ?? 0
            guard sets > 0 else { return nil }
            let setsText = formatSets(sets)
            return PlanWeeklySetsRow(
                group: group,
                name: group.displayName,
                sets: sets,
                setsText: setsText,
                accessibilityLabel: "\(group.displayName), \(setsText) planned sets"
            )
        }

        if !countedWorkout || rows.isEmpty {
            return .empty
        }

        let summary = rows.map { "\($0.name) \($0.setsText)" }.joined(separator: ", ")
        return PlanWeeklySetsPresentation(
            title: title,
            isEmpty: false,
            emptyTitle: emptyTitle,
            emptyMessage: emptyMessage,
            rows: rows,
            accessibilityLabel: "\(title). \(summary)"
        )
    }

    static func formatSets(_ sets: Double) -> String {
        if abs(sets - sets.rounded()) < 0.05 {
            return "\(Int(sets.rounded()))"
        }
        return String(format: "%.1f", sets)
    }

    /// Credits planned `recommendedSets` with the same primary / secondary weights as logged volume.
    static func credits(
        for row: WorkoutExercise,
        exercisesById: [UUID: Exercise]
    ) -> [(CanonicalMuscleGroup, Double)] {
        if let exerciseId = row.exerciseId, let exercise = exercisesById[exerciseId] {
            return MuscleVolumeRecoveryEngine.muscleCredits(for: exercise)
        }
        if case .flexible(let blueprint) = row.resolution {
            return muscleCredits(forMuscles: blueprint.targetedMuscles)
        }
        return []
    }

    private static func add(
        workout: Workout,
        exercisesById: [UUID: Exercise],
        into totals: inout [CanonicalMuscleGroup: Double]
    ) {
        for row in workout.exercises {
            let sets = Double(max(row.recommendedSets, 0))
            guard sets > 0 else { continue }
            for (group, weight) in credits(for: row, exercisesById: exercisesById) {
                totals[group, default: 0] += sets * weight
            }
        }
    }

    /// Same mapping as `MuscleVolumeRecoveryEngine.muscleCredits(for:)` using a muscle list.
    static func muscleCredits(forMuscles muscles: [MuscleGroup]) -> [(CanonicalMuscleGroup, Double)] {
        let mapped = muscles.compactMap(CanonicalMuscleGroup.canonical(for:))
        guard let primary = mapped.first else { return [] }
        var credits: [(CanonicalMuscleGroup, Double)] = [(primary, 1.0)]
        var seen: Set<CanonicalMuscleGroup> = [primary]
        for group in mapped.dropFirst() where seen.insert(group).inserted {
            credits.append((group, 0.5))
        }
        return credits
    }
}

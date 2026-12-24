//
//  PlanWeeklySetsAggregatorTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct PlanWeeklySetsAggregatorTests {
    @Test func emptyState_whenThereIsNoActiveProgram() {
        let presentation = PlanWeeklySetsAggregator.presentation(
            weekResolvedDays: [.unscheduled, .rest],
            workoutsById: [:],
            exercisesById: [:],
            hasActiveProgram: false
        )
        #expect(presentation.isEmpty)
        #expect(presentation.rows.isEmpty)
        #expect(presentation.emptyTitle == PlanWeeklySetsAggregator.emptyTitle)
        #expect(presentation == .empty)
    }

    @Test func emptyState_whenProgramHasNoPlannedWorkoutsThisWeek() {
        let presentation = PlanWeeklySetsAggregator.presentation(
            weekResolvedDays: [.rest, .rest, .unscheduled],
            workoutsById: [:],
            exercisesById: [:],
            hasActiveProgram: true
        )
        #expect(presentation.isEmpty)
        #expect(presentation.rows.isEmpty)
    }

    @Test func multiDaySplit_sumsRecommendedSetsAcrossTheWeek() {
        let bench = Exercise(
            id: UUID(),
            name: "Barbell Bench Press",
            description: "",
            targetedMuscles: [.chest, .frontDelts, .triceps],
            exerciseRole: .compound
        )
        let row = Exercise(
            id: UUID(),
            name: "Barbell Row",
            description: "",
            targetedMuscles: [.lats, .biceps],
            exerciseRole: .compound
        )
        let squat = Exercise(
            id: UUID(),
            name: "Barbell Back Squat",
            description: "",
            targetedMuscles: [.quads, .glutes],
            exerciseRole: .compound
        )

        let push = Workout(
            id: UUID(),
            name: "Push A",
            exercises: [WorkoutExercise(id: UUID(), exercise: bench, recommendedSets: 4)]
        )
        let pull = Workout(
            id: UUID(),
            name: "Pull A",
            exercises: [WorkoutExercise(id: UUID(), exercise: row, recommendedSets: 4)]
        )
        let legs = Workout(
            id: UUID(),
            name: "Legs A",
            exercises: [WorkoutExercise(id: UUID(), exercise: squat, recommendedSets: 5)]
        )

        let presentation = PlanWeeklySetsAggregator.presentation(
            weekResolvedDays: [
                .workout(.workout(push.id)),
                .rest,
                .workout(.workout(pull.id)),
                .rest,
                .workout(.workout(legs.id)),
                .rest,
                .unscheduled
            ],
            workoutsById: [push.id: push, pull.id: pull, legs.id: legs],
            exercisesById: [bench.id: bench, row.id: row, squat.id: squat],
            hasActiveProgram: true
        )

        #expect(!presentation.isEmpty)
        #expect(sets(.chest, in: presentation) == 4.0)
        #expect(sets(.shoulders, in: presentation) == 2.0)
        #expect(sets(.triceps, in: presentation) == 2.0)
        #expect(sets(.back, in: presentation) == 4.0)
        #expect(sets(.biceps, in: presentation) == 2.0)
        #expect(sets(.quads, in: presentation) == 5.0)
        #expect(sets(.glutes, in: presentation) == 2.5)
        #expect(presentation.rows.contains { $0.group == .chest && $0.setsText == "4" })
    }

    @Test func inclineBench_doesNotDoubleCountChest() {
        let incline = Exercise(
            id: UUID(),
            name: "Incline Bench Press",
            description: "",
            targetedMuscles: [.upperChest, .chest, .frontDelts, .triceps],
            exerciseRole: .compound
        )
        let credits = PlanWeeklySetsAggregator.credits(
            for: WorkoutExercise(id: UUID(), exercise: incline, recommendedSets: 3),
            exercisesById: [incline.id: incline]
        )
        #expect(credits.map(\.0) == [.chest, .shoulders, .triceps])
        #expect(credits.map(\.1) == [1.0, 0.5, 0.5])
    }

    @Test func flexibleSlotWithoutLibraryExercise_usesSlotMuscles() {
        let slot = WorkoutExercise(
            id: UUID(),
            resolution: .flexible(
                SlotBlueprint(
                    label: "Horizontal pull",
                    targetedMuscles: [.lats, .biceps],
                    recommendedSets: 3
                )
            ),
            recommendedSets: 3
        )
        let workout = Workout(id: UUID(), name: "Pull", exercises: [slot])
        let presentation = PlanWeeklySetsAggregator.presentation(
            weekResolvedDays: [.workout(.workout(workout.id))],
            workoutsById: [workout.id: workout],
            exercisesById: [:],
            hasActiveProgram: true
        )
        #expect(sets(.back, in: presentation) == 3.0)
        #expect(sets(.biceps, in: presentation) == 1.5)
    }

    private func sets(_ group: CanonicalMuscleGroup, in presentation: PlanWeeklySetsPresentation) -> Double {
        presentation.rows.first { $0.group == group }?.sets ?? 0
    }
}

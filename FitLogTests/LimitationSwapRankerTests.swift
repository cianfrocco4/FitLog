//
//  LimitationSwapRankerTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct LimitationSwapRankerTests {
    @Test func s1_avoidMatchedCandidatesMoveToFlaggedAvoid() {
        let bench = catalogExercise("Barbell Bench Press")
        let fly = catalogExercise("Dumbbell Flies")
        let result = LimitationSwapRanker.partition(
            candidates: [(bench, 90), (fly, 70)],
            limitations: [TrainingLimitation(region: .shoulder, mode: .avoid)],
            searchActive: false
        )
        #expect(result.recommended.map(\.exercise.id).contains(bench.id) == false)
        #expect(result.flaggedAvoid.map(\.exercise.id).contains(bench.id))
        #expect(result.badges[bench.id]?.label == "Avoid (Shoulder)")
    }

    @Test func s2_searchActiveStillKeepsAvoidOutOfRecommended() {
        let bench = catalogExercise("Barbell Bench Press")
        let fly = catalogExercise("Dumbbell Flies")
        let result = LimitationSwapRanker.partition(
            candidates: [(bench, 90), (fly, 70)],
            limitations: [TrainingLimitation(region: .shoulder, mode: .avoid)],
            searchActive: true
        )
        #expect(result.recommended.contains { $0.exercise.id == bench.id } == false)
        #expect(result.flaggedAvoid.contains { $0.exercise.id == bench.id })
    }

    @Test func s3_modifyMatchedCandidatesStayInTierWithBadge() {
        let bench = catalogExercise("Barbell Bench Press")
        let fly = catalogExercise("Machine Chest Press")
        let result = LimitationSwapRanker.partition(
            candidates: [(bench, 95), (fly, 80)],
            limitations: [TrainingLimitation(region: .shoulder, mode: .modifyCapLoad)],
            searchActive: false
        )
        #expect(result.recommended.map(\.exercise.id) == [bench.id, fly.id])
        #expect(result.recommended.map(\.score) == [95, 80])
        #expect(result.badges[bench.id]?.label == "Modify / cap load")
        #expect(result.flaggedAvoid.isEmpty)
    }

    @Test func s4_priorSubstitutionIsNotPinnedWhenAvoidMatched() {
        let bench = catalogExercise("Barbell Bench Press")
        let fly = catalogExercise("Dumbbell Flies")
        let result = LimitationSwapRanker.partition(
            candidates: [(bench, 90), (fly, 70)],
            limitations: [TrainingLimitation(region: .shoulder, mode: .avoid)],
            searchActive: false,
            priorSubstitutionID: bench.id
        )
        #expect(result.shouldPinPriorSubstitution == false)
    }

    @Test func s5_allSameMuscleCandidatesFlaggedProducesEmptyRecommended() {
        let bench = catalogExercise("Barbell Bench Press")
        let incline = catalogExercise("Incline Barbell Bench Press")
        let result = LimitationSwapRanker.partition(
            candidates: [(bench, 90), (incline, 85)],
            limitations: [TrainingLimitation(region: .shoulder, mode: .avoid)],
            searchActive: false
        )
        #expect(result.recommended.isEmpty)
        #expect(result.flaggedAvoid.count == 2)
        #expect(result.isEmptyRecommended)
    }

    private func catalogExercise(_ name: String) -> Exercise {
        StrengthExerciseSeed.allExercises().first { $0.name == name }
            ?? Exercise(id: UUID(), name: name, description: "", targetedMuscles: [.chest])
    }
}

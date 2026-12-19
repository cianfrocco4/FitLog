//
//  AdaptiveOverloadChipPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct AdaptiveOverloadChipPresentationTests {
    private let now = AdaptiveOverloadChipPresentationTests.fixedNow

    private static var fixedNow: Date {
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = 19
        components.hour = 12
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return calendar.date(from: components) ?? Date(timeIntervalSince1970: 1_766_145_600)
    }

    @Test func increaseLoadChipFormatsPoundsAndIsActionable() {
        let recommendation = AdaptiveOverloadRecommendation(
            kind: .increaseLoad,
            targetWeightLb: 140,
            targetReps: 8,
            targetSets: 3,
            targetRPE: 8,
            headline: "Ready to add load and reset reps.",
            factors: [AdaptiveFactor(source: .performance, summary: "Hit top of rep range")],
            confidence: .medium,
            disclaimer: ReadinessDailyPlanAdjustment.medicalFooter
        )
        let chip = AdaptiveOverloadChipPresentation.chip(from: recommendation, displayUnit: .pounds)
        #expect(chip != nil)
        #expect(chip?.title == "Add load · 140 lb × 8")
        #expect(chip?.displayWeight == 140)
        #expect(chip?.targetReps == 8)
        #expect(chip?.accessibilityLabel.contains("140 lb") == true)
    }

    @Test func increaseLoadChipConvertsKilograms() {
        let stored = WeightStoreConversion.storedPounds(displayValue: 62.5, unit: .kilograms)
        let recommendation = AdaptiveOverloadRecommendation(
            kind: .increaseLoad,
            targetWeightLb: stored,
            targetReps: 8,
            targetSets: 3,
            targetRPE: 8,
            headline: "Ready to add load and reset reps.",
            factors: [AdaptiveFactor(source: .performance, summary: "Hit top of rep range")],
            confidence: .medium,
            disclaimer: ReadinessDailyPlanAdjustment.medicalFooter
        )
        let chip = AdaptiveOverloadChipPresentation.chip(from: recommendation, displayUnit: .kilograms)
        #expect(chip?.unitLabel == "kg")
        #expect(chip?.title.contains("kg") == true)
        #expect(chip?.title.contains("lb") == false)
        let expected = WeightStoreConversion.formatPlateDisplay(62.5)
        #expect(chip?.title.contains(expected) == true)
    }

    @Test func maintainKindIsHiddenSoExistingLogNowChipStaysPut() {
        let recommendation = AdaptiveOverloadRecommendation(
            kind: .maintain,
            targetWeightLb: 135,
            targetReps: 8,
            targetSets: 3,
            targetRPE: 8,
            headline: "Repeat last working load and reps.",
            factors: [AdaptiveFactor(source: .performance, summary: "Hold current prescription")],
            confidence: .low,
            disclaimer: ReadinessDailyPlanAdjustment.medicalFooter
        )
        #expect(AdaptiveOverloadChipPresentation.isActionable(.maintain) == false)
        #expect(AdaptiveOverloadChipPresentation.chip(from: recommendation, displayUnit: .pounds) == nil)
    }

    @Test func deloadHoldAndRepsKindsAreActionable() {
        #expect(AdaptiveOverloadChipPresentation.isActionable(.deload))
        #expect(AdaptiveOverloadChipPresentation.isActionable(.proactiveDeload))
        #expect(AdaptiveOverloadChipPresentation.isActionable(.holdOrReduce))
        #expect(AdaptiveOverloadChipPresentation.isActionable(.increaseReps))
        #expect(AdaptiveOverloadChipPresentation.isActionable(.techniqueReset))
        #expect(
            AdaptiveOverloadChipPresentation.chipTitle(
                kind: .deload,
                weightText: "120",
                unitLabel: "lb",
                reps: 8
            ) == "Deload · 120 lb × 8"
        )
        #expect(
            AdaptiveOverloadChipPresentation.chipTitle(
                kind: .holdOrReduce,
                weightText: "125",
                unitLabel: "lb",
                reps: 6
            ) == "Hold · 125 lb × 6"
        )
    }

    @Test func sessionLookupPrefersNewestCompletedSessionsAndIgnoresLiveSession() {
        let exercise = Exercise(
            id: UUID(),
            name: "Barbell Bench Press",
            description: "",
            targetedMuscles: [.chest],
            exerciseRole: .compound
        )
        let older = session(exercise: exercise, daysAgo: 6, weight: 125, reps: 8)
        let newer = session(exercise: exercise, daysAgo: 2, weight: 135, reps: 10)
        let other = session(
            exercise: Exercise(id: UUID(), name: "Curl", description: "", targetedMuscles: [.biceps]),
            daysAgo: 1,
            weight: 30,
            reps: 12
        )
        var current = session(exercise: exercise, daysAgo: 0, weight: 185, reps: 5)
        current.endTime = nil

        let snapshots = AdaptiveOverloadSessionLookup.recentSnapshots(
            exerciseId: exercise.id,
            completedSessions: [older, newer, other],
            currentSession: current
        )
        #expect(snapshots.count == 2)
        #expect(snapshots[0].lastReps == 10)
        #expect(snapshots[0].topWeightLb == 135)
        #expect(snapshots[1].topWeightLb == 125)
    }

    @Test func liveSessionDoesNotClearComebackHold() {
        let exercise = Exercise(
            id: UUID(),
            name: "Barbell Bench Press",
            description: "",
            targetedMuscles: [.chest, .frontDelts, .triceps],
            exerciseRole: .compound,
            movementPattern: .horizontalPush
        )
        let lastCompleted = session(exercise: exercise, daysAgo: 20, weight: 135, reps: 8)
        var current = session(exercise: exercise, daysAgo: 0, weight: 135, reps: 8)
        current.endTime = nil

        let input = AdaptiveOverloadSessionLookup.makeInput(
            exercise: exercise,
            recommendedReps: "8-12",
            completedSessions: [lastCompleted],
            currentSession: current,
            readiness: nil,
            readinessAdjustment: nil,
            blockContext: nil,
            displayUnit: .pounds,
            now: now
        )
        let recommendation = AdaptiveOverloadEngine.recommend(input)
        #expect(recommendation.kind == .holdOrReduce)
        #expect(recommendation.headline.localizedCaseInsensitiveContains("Welcome back"))
        #expect(AdaptiveOverloadChipPresentation.chip(from: recommendation, displayUnit: .pounds) != nil)
    }

    @Test func bodyweightZeroLoadStillProducesChip() {
        let recommendation = AdaptiveOverloadRecommendation(
            kind: .increaseReps,
            targetWeightLb: 0,
            targetReps: 9,
            targetSets: 3,
            targetRPE: 8,
            headline: "Add a rep before jumping load.",
            factors: [AdaptiveFactor(source: .performance, summary: "Progressing — chase reps")],
            confidence: .medium,
            disclaimer: ReadinessDailyPlanAdjustment.medicalFooter
        )
        let chip = AdaptiveOverloadChipPresentation.chip(from: recommendation, displayUnit: .pounds)
        #expect(chip != nil)
        #expect(chip?.targetWeightLb == 0)
        #expect(chip?.title == "Add a rep · BW × 9")
        #expect(chip?.accessibilityLabel.contains("BW") == true)
        #expect(
            AdaptiveOverloadChipPresentation.chip(
                from: recommendation,
                displayUnit: .pounds,
                lastWorkingWeightLb: 0
            ) != nil
        )
    }

    @Test func assistedNegativeLoadDoesNotBecomeBodyweightChip() {
        let recommendation = AdaptiveOverloadRecommendation(
            kind: .increaseReps,
            targetWeightLb: 0,
            targetReps: 8,
            targetSets: 3,
            targetRPE: 8,
            headline: "Add a rep before jumping load.",
            factors: [AdaptiveFactor(source: .performance, summary: "Progressing — chase reps")],
            confidence: .medium,
            disclaimer: ReadinessDailyPlanAdjustment.medicalFooter
        )
        #expect(
            AdaptiveOverloadChipPresentation.chip(
                from: recommendation,
                displayUnit: .pounds,
                lastWorkingWeightLb: -40
            ) == nil
        )
    }

    @Test func latestUsableTopWeightIgnoresWarmupOnlySessionAndUsesTopLoad() {
        let exercise = Exercise(
            id: UUID(),
            name: "Pull-Up",
            description: "",
            targetedMuscles: [.lats],
            exerciseRole: .compound
        )
        let assisted = session(exercise: exercise, daysAgo: 3, weight: -40, reps: 8)
        var warmupOnly = session(exercise: exercise, daysAgo: 1, weight: 45, reps: 8)
        warmupOnly.exerciseLogs[0].loggedSets = [
            LoggedSet(
                id: UUID(),
                weight: 45,
                reps: 8,
                restTime: 60,
                timestamp: warmupOnly.startTime,
                setType: .warmup
            )
        ]
        #expect(
            AdaptiveOverloadSessionLookup.latestUsableTopWeightLb(
                exerciseId: exercise.id,
                completedSessions: [assisted, warmupOnly]
            ) == -40
        )

        var mixed = session(exercise: exercise, daysAgo: 2, weight: 25, reps: 6)
        mixed.exerciseLogs[0].loggedSets.append(
            LoggedSet(
                id: UUID(),
                weight: -20,
                reps: 8,
                restTime: 90,
                timestamp: mixed.startTime,
                setType: .working
            )
        )
        #expect(
            AdaptiveOverloadSessionLookup.latestUsableTopWeightLb(
                exerciseId: exercise.id,
                completedSessions: [mixed]
            ) == 25
        )
        let recommendation = AdaptiveOverloadRecommendation(
            kind: .increaseReps,
            targetWeightLb: 25,
            targetReps: 7,
            targetSets: 3,
            targetRPE: 8,
            headline: "Add a rep before jumping load.",
            factors: [AdaptiveFactor(source: .performance, summary: "Progressing — chase reps")],
            confidence: .medium,
            disclaimer: ReadinessDailyPlanAdjustment.medicalFooter
        )
        #expect(
            AdaptiveOverloadChipPresentation.chip(
                from: recommendation,
                displayUnit: .pounds,
                lastWorkingWeightLb: 25
            ) != nil
        )
    }

    @Test func engineBackedChipAppearsForTopOfRangeProgression() {
        let exercise = Exercise(
            id: UUID(),
            name: "Barbell Bench Press",
            description: "",
            targetedMuscles: [.chest, .frontDelts, .triceps],
            exerciseRole: .compound,
            movementPattern: .horizontalPush
        )
        let completed = session(exercise: exercise, daysAgo: 2, weight: 135, reps: 12, rpe: 7.5)
        let input = AdaptiveOverloadSessionLookup.makeInput(
            exercise: exercise,
            recommendedReps: "8-12",
            completedSessions: [completed],
            currentSession: nil,
            readiness: nil,
            readinessAdjustment: nil,
            blockContext: nil,
            displayUnit: .pounds,
            now: now
        )
        let recommendation = AdaptiveOverloadEngine.recommend(input)
        let chip = AdaptiveOverloadChipPresentation.chip(from: recommendation, displayUnit: .pounds)
        #expect(recommendation.kind == .increaseLoad)
        #expect(chip != nil)
        #expect((chip?.targetWeightLb ?? 0) > 135)
        #expect(chip?.targetReps == 8)
    }

    private func session(
        exercise: Exercise,
        daysAgo: Int,
        weight: Double,
        reps: Int,
        rpe: Double? = nil
    ) -> WorkoutSession {
        let start = now.addingTimeInterval(TimeInterval(-daysAgo * 24 * 3600))
        let workoutExercise = WorkoutExercise(id: UUID(), exercise: exercise, recommendedReps: "8-12")
        let set = LoggedSet(
            id: UUID(),
            weight: weight,
            reps: reps,
            restTime: 90,
            timestamp: start,
            setType: .working,
            rpe: rpe
        )
        let log = ExerciseLog(id: UUID(), workoutExercise: workoutExercise, loggedSets: [set, set, set])
        return WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push", exercises: [workoutExercise]),
            startTime: start,
            endTime: start.addingTimeInterval(3_000),
            exerciseLogs: [log]
        )
    }
}

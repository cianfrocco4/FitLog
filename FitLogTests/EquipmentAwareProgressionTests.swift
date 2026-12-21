//
//  EquipmentAwareProgressionTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct EquipmentAwareProgressionTests {
    private let now = EquipmentAwareProgressionTests.fixedNow
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return calendar
    }()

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

    @Test func doubleProgressionUsesMicroPlateDumbbellAndCableIncrements() {
        let dumbbell = exercise("Dumbbell Curl", "Dumbbell curl", role: .isolation)
        var micro = LoadIncrementConfiguration.default
        micro.exerciseOverrides[dumbbell.id] = UnitAwareIncrement(pounds: 2.5, kilograms: nil)

        let microResult = AdaptiveOverloadEngine.recommend(
            input(exercise: dumbbell, weight: 30, unit: .pounds),
            calendar: calendar,
            incrementConfiguration: micro
        )
        #expect(microResult.kind == .increaseLoad)
        #expect(abs(microResult.targetWeightLb - 32.5) < 0.001)

        let rackResult = AdaptiveOverloadEngine.recommend(
            input(exercise: dumbbell, weight: 30, unit: .pounds),
            calendar: calendar
        )
        #expect(abs(rackResult.targetWeightLb - 35) < 0.001)

        let cable = exercise("Seated Cable Row", "Mid-back cable row", role: .accessory)
        let cableResult = AdaptiveOverloadEngine.recommend(
            input(exercise: cable, weight: 80, unit: .pounds),
            calendar: calendar
        )
        #expect(cableResult.kind == .increaseLoad)
        #expect(abs(cableResult.targetWeightLb - 90) < 0.001)
        assertLoadable(cableResult.targetWeightLb, exercise: cable, unit: .pounds)
    }

    @Test func kilogramDoubleProgressionUsesEquipmentSteps() {
        let cable = exercise("Lat Pulldown (Wide Grip)", "Wide-grip pulldown", role: .accessory)
        let start = WeightStoreConversion.storedPounds(displayValue: 40, unit: .kilograms)
        let result = AdaptiveOverloadEngine.recommend(
            input(exercise: cable, weight: start, unit: .kilograms),
            calendar: calendar
        )
        let display = WeightStoreConversion.displayValue(storedPounds: result.targetWeightLb, unit: .kilograms)
        #expect(result.kind == .increaseLoad)
        #expect(abs(display - 45) < 0.05)
        assertLoadable(result.targetWeightLb, exercise: cable, unit: .kilograms)
    }

    @Test func advisorDoubleProgressionUsesResolvedIncrements() {
        let log = accessoryLog(name: "Dumbbell Curl", reps: "8-12")
        let suggestion = ProgressionAdvisor.suggest(
            for: log,
            lastWorkingSets: workingSets(weight: 30, reps: 12),
            exerciseRole: .accessory
        )
        #expect(suggestion?.weight == 35)
        #expect(suggestion?.reps == 8)

        var micro = LoadIncrementConfiguration.default
        let classified = EquipmentLoadIncrementResolver.exerciseForClassification(
            id: log.workoutExercise.exerciseId,
            name: "Dumbbell Curl"
        )
        micro.exerciseOverrides[classified.id] = UnitAwareIncrement(pounds: 2.5, kilograms: nil)
        let microSuggestion = ProgressionAdvisor.suggest(
            for: log,
            lastWorkingSets: workingSets(weight: 30, reps: 12),
            exerciseRole: .accessory,
            incrementConfiguration: micro,
            exercise: classified
        )
        #expect(microSuggestion?.weight == 32.5)
    }

    @Test func comebackDeloadReadinessAndLimitationTargetsStayLoadable() {
        let dumbbell = exercise("Dumbbell Bench Press", "Flat dumbbell press", role: .compound)
        let last: Double = 42.5

        let comeback14 = AdaptiveOverloadEngine.recommend(
            AdaptiveOverloadInput(
                exercise: dumbbell,
                targetRepRange: 8...12,
                recentSessions: [session(daysAgo: 14, weight: last, reps: 12)],
                readiness: measured(),
                displayUnit: .pounds,
                now: now
            ),
            calendar: calendar
        )
        #expect(comeback14.kind == .holdOrReduce)
        #expect(comeback14.targetWeightLb < last)
        assertLoadable(comeback14.targetWeightLb, exercise: dumbbell, unit: .pounds)
        #expect(comeback14.targetWeightLb != 42.5)

        let comeback28 = AdaptiveOverloadEngine.recommend(
            AdaptiveOverloadInput(
                exercise: dumbbell,
                targetRepRange: 8...12,
                recentSessions: [session(daysAgo: 28, weight: last, reps: 12)],
                readiness: measured(),
                displayUnit: .pounds,
                now: now
            ),
            calendar: calendar
        )
        #expect(comeback28.targetWeightLb <= last * 0.85 + 0.001)
        assertLoadable(comeback28.targetWeightLb, exercise: dumbbell, unit: .pounds)

        let deloadContext = BlockContext(
            blockId: UUID(),
            focus: BlockFocus(kind: .hypertrophy),
            volumeMultiplier: 1.0,
            progressionStrategy: .doubleProgression,
            weekIndexInBlock: 3,
            isDeloadBlock: true,
            blockDurationWeeks: 4
        )
        let deload = AdaptiveOverloadEngine.recommend(
            AdaptiveOverloadInput(
                exercise: dumbbell,
                targetRepRange: 8...12,
                recentSessions: [session(daysAgo: 1, weight: last, reps: 12)],
                readiness: measured(),
                blockContext: deloadContext,
                displayUnit: .pounds,
                now: now
            ),
            calendar: calendar
        )
        #expect(deload.kind == .deload)
        #expect(deload.targetWeightLb < last)
        assertLoadable(deload.targetWeightLb, exercise: dumbbell, unit: .pounds)

        let lowReadiness = AdaptiveOverloadEngine.recommend(
            AdaptiveOverloadInput(
                exercise: dumbbell,
                targetRepRange: 8...12,
                recentSessions: [session(daysAgo: 1, weight: 50, reps: 10)],
                readiness: measured(band: .low, score: 38),
                displayUnit: .pounds,
                now: now
            ),
            calendar: calendar
        )
        #expect(lowReadiness.kind == .holdOrReduce)
        #expect(lowReadiness.targetWeightLb < 50)
        assertLoadable(lowReadiness.targetWeightLb, exercise: dumbbell, unit: .pounds)

        let fractional = AdaptiveOverloadRecommendation(
            kind: .holdOrReduce,
            targetWeightLb: 37.3,
            targetReps: 8,
            targetSets: 2,
            targetRPE: 7.0,
            headline: "Welcome back — ease in with a lighter comeback load.",
            factors: [AdaptiveFactor(source: .performance, summary: "Returning after 16-day break")],
            confidence: .medium,
            disclaimer: ReadinessDailyPlanAdjustment.medicalFooter
        )
        let limited = LimitationOverloadAdjuster.apply(
            recommendation: fractional,
            match: .modifyCapLoad(regions: [.shoulder]),
            lastTopWeightLb: last,
            lastReps: 10,
            lastSets: 3,
            displayUnit: .pounds,
            exercise: dumbbell
        )
        #expect(limited.recommendation.targetWeightLb < last)
        assertLoadable(limited.recommendation.targetWeightLb, exercise: dumbbell, unit: .pounds)
        #expect(limited.recommendation.targetWeightLb != 37.3)
    }

    @Test func advisorComebackAndDeloadReRoundOntoDumbbellRack() {
        let log = accessoryLog(name: "Dumbbell Bench Press", reps: "8-12")
        let classified = exercise("Dumbbell Bench Press", "Flat dumbbell press", role: .compound)
        let comeback = ProgressionAdvisor.suggest(
            for: log,
            lastWorkingSets: workingSets(weight: 42.5, reps: 12),
            exerciseRole: .accessory,
            daysSinceLastPerformed: 21,
            exercise: classified
        )
        #expect(comeback != nil)
        #expect((comeback?.weight ?? 99) < 42.5)
        assertLoadable(comeback?.weight ?? -1, exercise: classified, unit: .pounds)

        let deload = ProgressionAdvisor.suggest(
            for: log,
            lastWorkingSets: workingSets(weight: 42.5, reps: 10),
            exerciseRole: .accessory,
            consecutiveMissed: 2,
            exercise: classified
        )
        #expect((deload?.weight ?? 99) < 42.5)
        assertLoadable(deload?.weight ?? -1, exercise: classified, unit: .pounds)
    }

    @Test func lightCableComebackDoesNotDropToBodyweight() {
        let cable = exercise("Seated Cable Row", "Mid-back cable row", role: .accessory)
        let result = AdaptiveOverloadEngine.recommend(
            AdaptiveOverloadInput(
                exercise: cable,
                targetRepRange: 8...12,
                recentSessions: [session(daysAgo: 21, weight: 10, reps: 12)],
                readiness: measured(),
                displayUnit: .pounds,
                now: now
            ),
            calendar: calendar
        )
        #expect(result.kind == .holdOrReduce)
        #expect(result.targetWeightLb > 0)
        assertLoadable(result.targetWeightLb, exercise: cable, unit: .pounds)
    }

    @Test func limitationWithoutExerciseKeepsAlreadySnappedKilogramTarget() {
        let kettlebell = exercise("Kettlebell Swing", "Hip-hinge kettlebell swing", role: .accessory)
        let snapped = WeightStoreConversion.storedPounds(displayValue: 16, unit: .kilograms)
        let recommendation = AdaptiveOverloadRecommendation(
            kind: .holdOrReduce,
            targetWeightLb: snapped,
            targetReps: 8,
            targetSets: 2,
            targetRPE: 7.0,
            headline: "Welcome back — ease in with a lighter comeback load.",
            factors: [AdaptiveFactor(source: .performance, summary: "Returning after 16-day break")],
            confidence: .medium,
            disclaimer: ReadinessDailyPlanAdjustment.medicalFooter
        )
        let last = WeightStoreConversion.storedPounds(displayValue: 20, unit: .kilograms)
        let withoutExercise = LimitationOverloadAdjuster.apply(
            recommendation: recommendation,
            match: .modifyCapLoad(regions: [.hip]),
            lastTopWeightLb: last,
            lastReps: 10,
            lastSets: 3,
            displayUnit: .kilograms
        )
        #expect(abs(withoutExercise.recommendation.targetWeightLb - snapped) < 0.001)

        let withExercise = LimitationOverloadAdjuster.apply(
            recommendation: recommendation,
            match: .modifyCapLoad(regions: [.hip]),
            lastTopWeightLb: last,
            lastReps: 10,
            lastSets: 3,
            displayUnit: .kilograms,
            exercise: kettlebell
        )
        let display = WeightStoreConversion.displayValue(
            storedPounds: withExercise.recommendation.targetWeightLb,
            unit: .kilograms
        )
        #expect(abs(display - 16) < 0.05)
    }

    @Test func advisorKilogramCableJumpUsesFiveKilogramStack() {
        let log = accessoryLog(name: "Seated Cable Row", reps: "8-12")
        let cable = exercise("Seated Cable Row", "Mid-back cable row", role: .accessory)
        let last = WeightStoreConversion.storedPounds(displayValue: 40, unit: .kilograms)
        let suggestion = ProgressionAdvisor.suggest(
            for: log,
            lastWorkingSets: workingSets(weight: last, reps: 12),
            exerciseRole: .accessory,
            displayUnit: .kilograms,
            exercise: cable
        )
        let display = WeightStoreConversion.displayValue(
            storedPounds: suggestion?.weight ?? 0,
            unit: .kilograms
        )
        #expect(abs(display - 45) < 0.05)
    }

    @Test func enginesStayPureAndIgnoreMissingConfiguration() {
        let bench = exercise("Barbell Bench Press", "Flat barbell bench press", role: .compound)
        let first = AdaptiveOverloadEngine.recommend(
            input(exercise: bench, weight: 135, unit: .pounds),
            calendar: calendar
        )
        let second = AdaptiveOverloadEngine.recommend(
            input(exercise: bench, weight: 135, unit: .pounds),
            calendar: calendar,
            incrementConfiguration: .default
        )
        #expect(first == second)
        #expect(first.targetWeightLb > 135)
        assertLoadable(first.targetWeightLb, exercise: bench, unit: .pounds)
    }

    // MARK: - Fixtures

    private func input(exercise: Exercise, weight: Double, unit: WeightDisplayUnit) -> AdaptiveOverloadInput {
        AdaptiveOverloadInput(
            exercise: exercise,
            targetRepRange: 8...12,
            recentSessions: [session(daysAgo: 1, weight: weight, reps: 12)],
            readiness: measured(),
            displayUnit: unit,
            now: now
        )
    }

    private func session(daysAgo: Int, weight: Double, reps: Int) -> ExerciseSessionSnapshot {
        let date = calendar.date(byAdding: .day, value: -daysAgo, to: now)
            ?? now.addingTimeInterval(TimeInterval(-daysAgo * 86_400))
        return ExerciseSessionSnapshot(
            date: date,
            workingSets: workingSets(weight: weight, reps: reps)
        )
    }

    private func workingSets(weight: Double, reps: Int) -> [LoggedSet] {
        (0..<3).map { index in
            LoggedSet(
                id: UUID(),
                weight: weight,
                reps: reps,
                restTime: 90,
                timestamp: now.addingTimeInterval(TimeInterval(index)),
                setType: .working,
                rpe: 7.5
            )
        }
    }

    private func exercise(
        _ name: String,
        _ description: String,
        role: ExerciseRole
    ) -> Exercise {
        Exercise(
            id: UUID(),
            name: name,
            description: description,
            targetedMuscles: [.chest],
            exerciseRole: role
        )
    }

    private func accessoryLog(name: String, reps: String) -> ExerciseLog {
        ExerciseLog(
            id: UUID(),
            workoutExercise: WorkoutExercise(
                id: UUID(),
                resolution: .concrete(ExerciseSnapshot(
                    exerciseId: UUID(),
                    nameAtTimeOfLog: name
                )),
                defaultRestTime: 90,
                recommendedSets: 3,
                recommendedReps: reps
            ),
            loggedSets: []
        )
    }

    private func measured(band: ReadinessBand = .good, score: Int = 72) -> ReadinessScore {
        ReadinessScore(
            id: UUID(),
            dayKey: "2026-12-19",
            computedAt: now,
            score: score,
            band: band,
            summary: band.displayTitle,
            components: [
                ReadinessComponent(
                    kind: .sleep,
                    score: Double(score),
                    weight: 1,
                    detail: "Measured sleep available.",
                    isAvailable: true
                )
            ]
        )
    }

    private func assertLoadable(
        _ storedPounds: Double,
        exercise: Exercise,
        unit: WeightDisplayUnit,
        configuration: LoadIncrementConfiguration = .default
    ) {
        #expect(storedPounds.isFinite)
        #expect(storedPounds >= 0)
        #expect(
            EquipmentLoadIncrementResolver.isLoadable(
                storedPounds: storedPounds,
                exercise: exercise,
                unit: unit,
                configuration: configuration
            )
        )
    }
}

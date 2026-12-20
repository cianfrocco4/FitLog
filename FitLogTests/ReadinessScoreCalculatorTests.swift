//
//  ReadinessScoreCalculatorTests.swift
//  FitLogTests
//

import Testing
@testable import FitLog

struct ReadinessScoreCalculatorTests {

    @Test func highHRVAndSleep_producesGoodScore() {
        let inputs = ReadinessInputs(
            hrvSDNNMs: 80,
            hrvBaselineMs: 70,
            restingHeartRateBpm: 52,
            restingHeartRateBaselineBpm: 55,
            sleepHours: 7.5,
            restorativeSleepFraction: 0.4,
            recentHardSets: 10,
            typicalHardSets72h: 12
        )
        let score = ReadinessScoreCalculator.calculate(inputs: inputs, dayKey: "2026-06-28")
        #expect(score.score >= 65)
        #expect(score.band == .good || score.band == .optimal)
    }

    @Test func missingHealthData_stillReturnsScore() {
        let inputs = ReadinessInputs(
            hrvSDNNMs: nil,
            hrvBaselineMs: nil,
            restingHeartRateBpm: nil,
            restingHeartRateBaselineBpm: nil,
            sleepHours: nil,
            restorativeSleepFraction: nil,
            recentHardSets: 24,
            typicalHardSets72h: 12
        )
        let score = ReadinessScoreCalculator.calculate(inputs: inputs, dayKey: "2026-06-28")
        #expect(score.score >= 0 && score.score <= 100)
        #expect(!score.summary.isEmpty)
    }

    @Test func trainingOnlyInputs_reflectsTrainingLoadNotLow() {
        let inputs = ReadinessInputs(
            hrvSDNNMs: nil,
            hrvBaselineMs: nil,
            restingHeartRateBpm: nil,
            restingHeartRateBaselineBpm: nil,
            sleepHours: nil,
            restorativeSleepFraction: nil,
            recentHardSets: 10,
            typicalHardSets72h: 12
        )
        let score = ReadinessScoreCalculator.calculate(inputs: inputs, dayKey: "2026-06-28")
        #expect(score.score >= 45)
        #expect(score.band != .low)
        let load = score.components.first { $0.kind == .trainingLoad }
        #expect(load?.isAvailable == true)
        #expect(abs((load?.score ?? 0) - ReadinessScoreCalculator.trainingLoadScore(ratio: 10.0 / 12.0)) < 0.001)
        #expect(score.score == Int(ReadinessScoreCalculator.trainingLoadScore(ratio: 10.0 / 12.0).rounded()))
        #expect(load?.detail.contains("10 hard sets in the 72 hours before today") == true)
        #expect(load?.detail.contains("typical 12") == true)
    }

    @Test func heavyTrainingLoad_lowersScore() {
        let inputs = ReadinessInputs(
            hrvSDNNMs: 70,
            hrvBaselineMs: 70,
            restingHeartRateBpm: 55,
            restingHeartRateBaselineBpm: 55,
            sleepHours: 7,
            restorativeSleepFraction: 0.35,
            recentHardSets: 40,
            typicalHardSets72h: 12
        )
        let score = ReadinessScoreCalculator.calculate(inputs: inputs, dayKey: "2026-06-28")
        let load = score.components.first { $0.kind == .trainingLoad }
        #expect(load?.score ?? 100 < 60)
        #expect(load?.detail.contains("High training load") == true)
        #expect(load?.detail.contains("40 hard sets") == true)
    }

    @Test func lightTrainingLoad_mentionsTypicalComparison() {
        let inputs = ReadinessInputs(
            hrvSDNNMs: nil,
            hrvBaselineMs: nil,
            restingHeartRateBpm: nil,
            restingHeartRateBaselineBpm: nil,
            sleepHours: nil,
            restorativeSleepFraction: nil,
            recentHardSets: 2,
            typicalHardSets72h: 12
        )
        let score = ReadinessScoreCalculator.calculate(inputs: inputs, dayKey: "2026-06-28")
        let load = score.components.first { $0.kind == .trainingLoad }
        #expect(abs((load?.score ?? 0) - ReadinessScoreCalculator.trainingLoadScore(ratio: 2.0 / 12.0)) < 0.001)
        #expect(load?.detail.contains("Light training load") == true)
        #expect(load?.detail.contains("vs a typical 12") == true)
    }

    @Test func trainingLoadKind_explainsWhatCounts() {
        let explanation = ReadinessComponentKind.trainingLoad.methodologyExplanation ?? ""
        #expect(explanation.contains("72 hours before today"))
        #expect(explanation.contains("working"))
        #expect(explanation.contains("Warm-ups"))
        #expect(explanation.contains("28 days before today"))
        #expect(ReadinessComponentKind.sleep.methodologyExplanation == nil)
    }

    @Test func placeholderScore_isNotMeasured() {
        let placeholder = ReadinessScore.placeholder(dayKey: "2026-06-28")
        #expect(placeholder.score == 0)
        #expect(placeholder.band == .moderate)
        #expect(!placeholder.isMeasured)
    }

    @Test func cachedDetail_suppliesTileMeasurementWithoutCompactValue() {
        let hrv = ReadinessComponent(
            kind: .hrv,
            score: 80,
            weight: 0.3,
            detail: "HRV 74 ms is near your 28-day baseline.",
            isAvailable: true
        )
        let sleep = ReadinessComponent(
            kind: .sleep,
            score: 80,
            weight: 0.3,
            detail: "You slept 7h 48m — solid recovery duration.",
            isAvailable: true
        )
        let heart = ReadinessComponent(
            kind: .restingHeartRate,
            score: 70,
            weight: 0.2,
            detail: "Resting HR 51 bpm is near your baseline.",
            isAvailable: true
        )
        let missing = ReadinessComponent(
            kind: .hrv,
            score: 0,
            weight: 0.3,
            detail: "No HRV data from Apple Health yet.",
            isAvailable: false
        )
        #expect(hrv.tileMeasurement == "74 ms")
        #expect(sleep.tileMeasurement == "7h 48m")
        #expect(heart.tileMeasurement == "51 bpm")
        #expect(missing.tileMeasurement == nil)
    }

    @Test func loadCurve_controlPoints() {
        #expect(ReadinessScoreCalculator.trainingLoadScore(ratio: 0) == 85)
        #expect(ReadinessScoreCalculator.trainingLoadScore(ratio: 0.8) == 82)
        #expect(ReadinessScoreCalculator.trainingLoadScore(ratio: 1.0) == 78)
        #expect(ReadinessScoreCalculator.trainingLoadScore(ratio: 1.3) == 68)
        #expect(ReadinessScoreCalculator.trainingLoadScore(ratio: 1.6) == 58)
        #expect(ReadinessScoreCalculator.trainingLoadScore(ratio: 2.0) == 50)
        #expect(ReadinessScoreCalculator.trainingLoadScore(ratio: 2.5) == 45)
        #expect(ReadinessScoreCalculator.trainingLoadScore(ratio: 3.0) == 45)
    }

    @Test func loadCurve_monotonicNonIncreasing() {
        var previous = ReadinessScoreCalculator.trainingLoadScore(ratio: 0)
        var ratio = 0.05
        while ratio <= 3.0 {
            let score = ReadinessScoreCalculator.trainingLoadScore(ratio: ratio)
            #expect(score <= previous + 0.000_1)
            previous = score
            ratio += 0.05
        }
    }

    @Test func loadCurve_noCliffJumps() {
        var previous = ReadinessScoreCalculator.trainingLoadScore(ratio: 0)
        var ratio = 0.05
        while ratio <= 3.0 {
            let score = ReadinessScoreCalculator.trainingLoadScore(ratio: ratio)
            #expect(abs(score - previous) <= 2)
            previous = score
            ratio += 0.05
        }
    }

    @Test func loadCurve_clampedBetween45And85() {
        for ratio in stride(from: -0.5, through: 4.0, by: 0.05) {
            let score = ReadinessScoreCalculator.trainingLoadScore(ratio: ratio)
            #expect(score >= 45)
            #expect(score <= 85)
        }
    }

    @Test func loadCurve_floorIsModerateBand() {
        #expect(ReadinessScoreCalculator.band(for: 45) == .moderate)
        #expect(ReadinessScoreCalculator.trainingLoadScore(ratio: 10) == 45)
    }

    @Test func trainingLoadOnly_neverLow() {
        for recent in [0, 6, 12, 18, 24, 36, 60, 120] {
            let inputs = ReadinessInputs(
                hrvSDNNMs: nil,
                hrvBaselineMs: nil,
                restingHeartRateBpm: nil,
                restingHeartRateBaselineBpm: nil,
                sleepHours: nil,
                restorativeSleepFraction: nil,
                recentHardSets: recent,
                typicalHardSets72h: 12
            )
            let score = ReadinessScoreCalculator.calculate(inputs: inputs, dayKey: "2026-06-28")
            #expect(score.score >= 45)
            #expect(score.band != .low)
        }
    }
}

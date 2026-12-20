//
//  LimitationOverloadAdjusterTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct LimitationOverloadAdjusterTests {
    @Test func o1_avoidWinsOverIncreaseLoad() {
        let recommendation = makeRecommendation(kind: .increaseLoad, weight: 145, reps: 8, sets: 3, rpe: 8.0)
        let outcome = LimitationOverloadAdjuster.apply(
            recommendation: recommendation,
            match: .avoid(regions: [.shoulder]),
            lastTopWeightLb: 135,
            lastReps: 10,
            lastSets: 3,
            displayUnit: .pounds
        )
        #expect(outcome.offerSwap)
        #expect(outcome.suppressBeatPrevious)
        #expect(outcome.suppressIncreaseSuggestions)
        #expect(outcome.notice?.headline == "Flagged to avoid (Shoulder) — swap exercise")
        #expect(outcome.notice?.detail == LimitationCopy.clinicianNotice)
    }

    @Test func o2_avoidWinsOverScheduledDeload() {
        let recommendation = makeRecommendation(
            kind: .deload,
            weight: 120,
            reps: 10,
            sets: 2,
            rpe: 6.5,
            headline: "Scheduled deload — lighter load, fewer sets."
        )
        let outcome = LimitationOverloadAdjuster.apply(
            recommendation: recommendation,
            match: .avoid(regions: [.knee]),
            lastTopWeightLb: 135,
            lastReps: 10,
            lastSets: 3,
            displayUnit: .pounds
        )
        #expect(outcome.offerSwap)
        #expect(outcome.suppressBeatPrevious)
        #expect(outcome.notice?.headline == "Flagged to avoid (Knee) — swap exercise")
    }

    @Test func o3_modifyConvertsIncreaseLoadToMaintain() {
        let recommendation = makeRecommendation(kind: .increaseLoad, weight: 145, reps: 8, sets: 3, rpe: 8.0)
        let outcome = LimitationOverloadAdjuster.apply(
            recommendation: recommendation,
            match: .modifyCapLoad(regions: [.shoulder]),
            lastTopWeightLb: 135,
            lastReps: 10,
            lastSets: 3,
            displayUnit: .pounds
        )
        #expect(outcome.recommendation.kind == .maintain)
        #expect(outcome.recommendation.targetWeightLb == 135)
        #expect(outcome.recommendation.targetReps == 10)
        #expect(outcome.recommendation.targetRPE == 7.0)
        #expect(outcome.recommendation.headline == "Modify / cap load (Shoulder) — hold last load.")
        #expect(outcome.suppressBeatPrevious)
        #expect(outcome.suppressIncreaseSuggestions)
        #expect(outcome.recommendation.factors.contains { $0.summary == "Modify / cap load — Shoulder limitation" })
    }

    @Test func o4_modifyConvertsIncreaseRepsToMaintain() {
        let recommendation = makeRecommendation(kind: .increaseReps, weight: 135, reps: 11, sets: 3, rpe: 8.0)
        let outcome = LimitationOverloadAdjuster.apply(
            recommendation: recommendation,
            match: .modifyCapLoad(regions: [.knee]),
            lastTopWeightLb: 135,
            lastReps: 10,
            lastSets: 3,
            displayUnit: .pounds
        )
        #expect(outcome.recommendation.kind == .maintain)
        #expect(outcome.recommendation.targetWeightLb == 135)
        #expect(outcome.recommendation.targetReps == 10)
        #expect(outcome.recommendation.targetRPE <= 7.0)
    }

    @Test func o5_modifyKeepsScheduledDeloadNumbersAndCapsRPE() {
        let recommendation = makeRecommendation(
            kind: .deload,
            weight: 120,
            reps: 10,
            sets: 2,
            rpe: 6.5,
            headline: "Scheduled deload — lighter load, fewer sets."
        )
        let outcome = LimitationOverloadAdjuster.apply(
            recommendation: recommendation,
            match: .modifyCapLoad(regions: [.lowerBack]),
            lastTopWeightLb: 135,
            lastReps: 10,
            lastSets: 3,
            displayUnit: .pounds
        )
        #expect(outcome.recommendation.kind == .deload)
        #expect(outcome.recommendation.targetWeightLb == 120)
        #expect(outcome.recommendation.headline == "Scheduled deload — lighter load, fewer sets.")
        #expect(outcome.recommendation.targetRPE == 6.5)
        #expect(outcome.suppressBeatPrevious)
        #expect(outcome.recommendation.factors.contains { $0.summary == "Modify / cap load (Lower back limitation)" })
    }

    @Test func o6_modifyKeepsShortComebackAndCapsLoadAndRPE() {
        let recommendation = makeRecommendation(
            kind: .holdOrReduce,
            weight: 121.5,
            reps: 8,
            sets: 2,
            rpe: 7.0,
            headline: "Welcome back — ease in with a lighter comeback load.",
            factors: [AdaptiveFactor(source: .performance, summary: "Returning after 16-day break")]
        )
        let outcome = LimitationOverloadAdjuster.apply(
            recommendation: recommendation,
            match: .modifyCapLoad(regions: [.hip]),
            lastTopWeightLb: 135,
            lastReps: 10,
            lastSets: 3,
            displayUnit: .pounds
        )
        #expect(outcome.recommendation.kind == .holdOrReduce)
        #expect(outcome.recommendation.headline == "Welcome back — ease in with a lighter comeback load.")
        #expect(outcome.recommendation.targetWeightLb <= 135)
        #expect(outcome.recommendation.targetRPE <= 7.0)
        #expect(outcome.suppressBeatPrevious)
    }

    @Test func o7_modifyKeepsLongComebackAndCapsLoadAndRPE() {
        let recommendation = makeRecommendation(
            kind: .holdOrReduce,
            weight: 115,
            reps: 8,
            sets: 2,
            rpe: 6.5,
            headline: "Welcome back — start light and rebuild momentum.",
            factors: [AdaptiveFactor(source: .performance, summary: "Returning after 30-day break")]
        )
        let outcome = LimitationOverloadAdjuster.apply(
            recommendation: recommendation,
            match: .modifyCapLoad(regions: [.knee]),
            lastTopWeightLb: 135,
            lastReps: 10,
            lastSets: 3,
            displayUnit: .pounds
        )
        #expect(outcome.recommendation.headline == "Welcome back — start light and rebuild momentum.")
        #expect(outcome.recommendation.targetWeightLb == 115)
        #expect(outcome.recommendation.targetRPE == 6.5)
        #expect(outcome.suppressBeatPrevious)
    }

    @Test func o8_modifyKeepsProactiveDeloadButNeverRaisesLoad() {
        let recommendation = makeRecommendation(
            kind: .proactiveDeload,
            weight: 120,
            reps: 8,
            sets: 2,
            rpe: 7.0,
            headline: "Proactive deload — back off load and volume."
        )
        let outcome = LimitationOverloadAdjuster.apply(
            recommendation: recommendation,
            match: .modifyCapLoad(regions: [.shoulder]),
            lastTopWeightLb: 135,
            lastReps: 10,
            lastSets: 3,
            displayUnit: .pounds
        )
        #expect(outcome.recommendation.kind == .proactiveDeload)
        #expect(outcome.recommendation.targetWeightLb <= 135)
        #expect(outcome.recommendation.targetRPE <= 7.0)
        #expect(outcome.recommendation.targetSets <= 3)
        #expect(outcome.suppressIncreaseSuggestions)
    }

    @Test func o9_modifyKeepsLowReadinessHoldAndCapsRPE() {
        let recommendation = makeRecommendation(
            kind: .holdOrReduce,
            weight: 128,
            reps: 8,
            sets: 2,
            rpe: 7.5,
            headline: "Low readiness — hold or slightly reduce.",
            factors: [AdaptiveFactor(source: .readiness, summary: "Low readiness")]
        )
        let outcome = LimitationOverloadAdjuster.apply(
            recommendation: recommendation,
            match: .modifyCapLoad(regions: [.elbow]),
            lastTopWeightLb: 135,
            lastReps: 10,
            lastSets: 3,
            displayUnit: .pounds
        )
        #expect(outcome.recommendation.kind == .holdOrReduce)
        #expect(outcome.recommendation.targetWeightLb <= 135)
        #expect(outcome.recommendation.targetRPE == 7.0)
        #expect(outcome.suppressBeatPrevious)
    }

    @Test func o10_missingRPEAndNoHealthDoNotChangeLimitationBehaviorAndNoneIsUnchanged() {
        let recommendation = makeRecommendation(
            kind: .increaseLoad,
            weight: 145,
            reps: 8,
            sets: 3,
            rpe: 8.0,
            factors: [AdaptiveFactor(source: .readiness, summary: AdaptiveOverloadEngine.healthKitUnavailableFactor)]
        )
        let modified = LimitationOverloadAdjuster.apply(
            recommendation: recommendation,
            match: .modifyCapLoad(regions: [.wrist]),
            lastTopWeightLb: 135,
            lastReps: 10,
            lastSets: 3,
            displayUnit: .kilograms
        )
        #expect(modified.recommendation.kind == .maintain)
        #expect(modified.recommendation.targetRPE == 7.0)

        let unchanged = LimitationOverloadAdjuster.apply(
            recommendation: recommendation,
            match: .none,
            lastTopWeightLb: 135,
            lastReps: 10,
            lastSets: 3,
            displayUnit: .pounds
        )
        #expect(unchanged.recommendation == recommendation)
        #expect(unchanged.notice == nil)
        #expect(unchanged.suppressBeatPrevious == false)
        #expect(unchanged.suppressIncreaseSuggestions == false)
        #expect(unchanged.offerSwap == false)
    }

    private func makeRecommendation(
        kind: AdaptiveOverloadKind,
        weight: Double,
        reps: Int,
        sets: Int,
        rpe: Double,
        headline: String = "Ready to add load and reset reps.",
        factors: [AdaptiveFactor] = [AdaptiveFactor(source: .performance, summary: "Hit top of rep range")]
    ) -> AdaptiveOverloadRecommendation {
        AdaptiveOverloadRecommendation(
            kind: kind,
            targetWeightLb: weight,
            targetReps: reps,
            targetSets: sets,
            targetRPE: rpe,
            headline: headline,
            factors: factors,
            confidence: .medium,
            disclaimer: ReadinessDailyPlanAdjustment.medicalFooter
        )
    }
}

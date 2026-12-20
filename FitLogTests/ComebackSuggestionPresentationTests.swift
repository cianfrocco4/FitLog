//
//  ComebackSuggestionPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct ComebackSuggestionPresentationTests {

    @Test func beatPreviousHiddenWhenComebackTierIsNotNone() {
        #expect(
            ComebackSuggestionPresentation.showsBeatPrevious(
                comebackTier: .short,
                isScheduledDeload: false,
                hasIncreaseSuggestion: true
            ) == false
        )
        #expect(
            ComebackSuggestionPresentation.showsBeatPrevious(
                comebackTier: .long,
                isScheduledDeload: false,
                hasIncreaseSuggestion: true
            ) == false
        )
        #expect(
            ComebackSuggestionPresentation.showsBeatPrevious(
                comebackTier: .none,
                isScheduledDeload: true,
                hasIncreaseSuggestion: true
            ) == false
        )
    }

    @Test func beatPreviousShownAtThirteenDaysWithIncrease() {
        let now = ComebackSuggestionPresentationTests.fixedNow
        let calendar = ComebackSuggestionPresentationTests.utcCalendar
        let thirteenDaysAgo = calendar.date(byAdding: .day, value: -13, to: now)
            ?? now.addingTimeInterval(-13 * 86_400)
        let sessions = [
            ExerciseSessionSnapshot(
                date: thirteenDaysAgo,
                workingSets: workingSets(weight: 135, reps: 12, count: 3)
            )
        ]
        let tier = AdaptiveOverloadEngine.comebackTier(
            recentSessions: sessions,
            now: now,
            calendar: calendar
        )
        #expect(tier == .none)
        #expect(
            ComebackSuggestionPresentation.showsBeatPrevious(
                comebackTier: tier,
                isScheduledDeload: false,
                hasIncreaseSuggestion: true
            )
        )
    }

    @Test func comebackTargetNeverExceedsLastWorkingWeight() {
        let recommendation = AdaptiveOverloadRecommendation(
            kind: .holdOrReduce,
            targetWeightLb: 122.5,
            targetReps: 8,
            targetSets: 2,
            targetRPE: 7.0,
            headline: "Welcome back — ease in with a lighter comeback load.",
            factors: [AdaptiveFactor(source: .performance, summary: "Returning after 21-day break")],
            confidence: .medium,
            disclaimer: ReadinessDailyPlanAdjustment.medicalFooter
        )
        let advisor = InlineProgressionTarget(
            weight: 140,
            reps: 8,
            rpe: 8,
            hint: "Linear +5 lb",
            suggestsPRAttempt: false
        )
        let adjusted = ComebackSuggestionPresentation.adjustedSuggestion(
            advisorSuggestion: advisor,
            comebackTier: .short,
            daysSinceLastPerformed: 21,
            lastWorkingWeightLb: 135,
            recommendation: recommendation,
            isScheduledDeload: false
        )
        #expect(adjusted?.weight == 122.5)
        #expect(adjusted?.weight ?? 999 <= 135)
        #expect(adjusted?.reps == 8)
        #expect(adjusted?.rpe == 7.0)
        #expect(adjusted?.hint == "Comeback — returning after 21-day break")
        #expect(adjusted?.suggestsPRAttempt == false)
    }

    @Test func chipLastWeightUsesTopSetDuringComebackRamp() {
        let last = ComebackSuggestionPresentation.chipLastWeightLb(
            displayedFirstSetWeightLb: 95,
            topWorkingWeightLb: 135,
            comebackTier: .short,
            isScheduledDeload: false
        )
        #expect(last == 135)

        let recommendation = AdaptiveOverloadRecommendation(
            kind: .holdOrReduce,
            targetWeightLb: 121.5,
            targetReps: 8,
            targetSets: 2,
            targetRPE: 7.0,
            headline: "Welcome back — ease in with a lighter comeback load.",
            factors: [AdaptiveFactor(source: .performance, summary: "Returning after 21-day break")],
            confidence: .medium,
            disclaimer: ReadinessDailyPlanAdjustment.medicalFooter
        )
        let adjusted = ComebackSuggestionPresentation.adjustedSuggestion(
            advisorSuggestion: InlineProgressionTarget(
                weight: 140,
                reps: 8,
                rpe: 8,
                hint: "Linear +5 lb"
            ),
            comebackTier: .short,
            daysSinceLastPerformed: 21,
            lastWorkingWeightLb: last,
            recommendation: recommendation,
            isScheduledDeload: false
        )
        #expect(adjusted?.weight == 121.5)
        #expect((adjusted?.weight ?? 999) <= (last ?? 0))
        #expect((adjusted?.weight ?? 0) > 95)
    }

    @Test func chipLastWeightKeepsFirstSetWhenProgressingNormally() {
        let last = ComebackSuggestionPresentation.chipLastWeightLb(
            displayedFirstSetWeightLb: 95,
            topWorkingWeightLb: 135,
            comebackTier: .none,
            isScheduledDeload: false
        )
        #expect(last == 95)
    }

    @Test func chipLastRepsUsesTopSetDuringComebackRamp() {
        let snapshot = ExerciseSessionSnapshot(
            date: Self.fixedNow,
            workingSets: [
                LoggedSet(id: UUID(), weight: 95, reps: 12, restTime: 90, timestamp: Self.fixedNow, setType: .working),
                LoggedSet(id: UUID(), weight: 115, reps: 10, restTime: 90, timestamp: Self.fixedNow, setType: .working),
                LoggedSet(id: UUID(), weight: 135, reps: 8, restTime: 90, timestamp: Self.fixedNow, setType: .working),
                LoggedSet(id: UUID(), weight: 135, reps: 6, restTime: 90, timestamp: Self.fixedNow, setType: .working),
                LoggedSet(id: UUID(), weight: 125, reps: 8, restTime: 90, timestamp: Self.fixedNow, setType: .working),
                LoggedSet(id: UUID(), weight: 145, reps: 5, restTime: 90, timestamp: Self.fixedNow, setType: .working)
            ]
        )
        #expect(snapshot.topWeightLb == 145)
        #expect(snapshot.lastReps == 5)
        #expect(
            ComebackSuggestionPresentation.chipLastReps(
                displayedFirstSetReps: 12,
                topSetReps: snapshot.lastReps,
                comebackTier: .short,
                isScheduledDeload: false
            ) == 5
        )
        #expect(
            ComebackSuggestionPresentation.chipLastReps(
                displayedFirstSetReps: 12,
                topSetReps: snapshot.lastReps,
                comebackTier: .none,
                isScheduledDeload: false
            ) == 12
        )
    }

    private static var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return calendar
    }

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

    private func workingSets(weight: Double, reps: Int, count: Int) -> [LoggedSet] {
        (0..<count).map { index in
            LoggedSet(
                id: UUID(),
                weight: weight,
                reps: reps,
                restTime: 90,
                timestamp: Self.fixedNow.addingTimeInterval(TimeInterval(index)),
                setType: .working,
                rpe: 7.5
            )
        }
    }
}

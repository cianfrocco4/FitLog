//
//  ConsistencyLockProgressionPolicyTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct ConsistencyLockProgressionPolicyTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    @Test func activeLockSuppressesConsecutiveMissDeload() {
        let adjusted = ConsistencyLockProgressionPolicy.adjustedConsecutiveMissed(
            3,
            windows: [],
            lastPerformed: day(2026, 6, 8),
            now: day(2026, 6, 12),
            calendar: calendar,
            activeLock: true
        )
        #expect(adjusted == 0)

        let suggestion = ProgressionAdvisor.suggest(
            for: compoundLog(),
            lastWorkingSets: compoundSets(),
            exerciseRole: .compound,
            consecutiveMissed: 3,
            consistencyLockActive: true
        )
        #expect(suggestion != nil)
        #expect(suggestion!.weight >= 185)
        #expect(!suggestion!.hint.localizedCaseInsensitiveContains("missed"))
    }

    @Test func shortPlannedBreakDoesNotResetProgression() {
        let window = ConsistencyLockWindow(
            startDate: day(2026, 6, 9),
            plannedEndDate: day(2026, 6, 12),
            endedAt: day(2026, 6, 13),
            reason: .plannedBreak,
            calendar: calendar
        )
        #expect(
            ConsistencyLockProgressionPolicy.isShortPlannedBreak(
                windows: [window],
                lastPerformed: day(2026, 6, 8),
                now: day(2026, 6, 13),
                calendar: calendar
            )
        )
        let suggestion = ProgressionAdvisor.suggest(
            for: compoundLog(),
            lastWorkingSets: compoundSets(),
            exerciseRole: .compound,
            consecutiveMissed: 2,
            daysSinceLastPerformed: 5,
            shortPlannedBreak: true
        )
        #expect(suggestion != nil)
        #expect(suggestion!.weight > 185)
    }

    @Test func longHiatusStillUsesComebackRamp() {
        #expect(ConsistencyLockProgressionPolicy.preservesComebackRamp(daysSinceLastPerformed: 21))
        let suggestion = ProgressionAdvisor.suggest(
            for: compoundLog(),
            lastWorkingSets: compoundSets(),
            exerciseRole: .compound,
            consecutiveMissed: 0,
            daysSinceLastPerformed: 21,
            consistencyLockActive: false,
            shortPlannedBreak: false
        )
        #expect(suggestion != nil)
        #expect(suggestion!.weight <= 185 * 0.90)
        #expect(suggestion!.hint.localizedCaseInsensitiveContains("Comeback"))
    }

    @Test func activeLockSuppressesLiveComebackUntilExpiryReconcile() throws {
        let store = InMemoryConsistencyLockStore(calendar: calendar)
        _ = try store.start(
            reason: .plannedBreak,
            plannedEndDate: day(2026, 6, 28),
            note: nil,
            now: day(2026, 6, 8),
            calendar: calendar
        )

        let duringPause = ConsistencyLockRuntime.liveProgressionProtection(
            completedWorkouts: [day(2026, 6, 7, hour: 18)],
            lastPerformed: day(2026, 6, 7),
            now: day(2026, 6, 28, hour: 12),
            calendar: calendar,
            store: store
        )
        #expect(duringPause.lockActive)
        #expect(duringPause.suppressesComeback)

        let pausedSuggestion = ProgressionAdvisor.suggest(
            for: compoundLog(),
            lastWorkingSets: compoundSets(),
            exerciseRole: .compound,
            daysSinceLastPerformed: 21,
            consistencyLockActive: duringPause.lockActive
        )
        #expect(pausedSuggestion != nil)
        #expect(pausedSuggestion!.weight >= 185)
        #expect(!pausedSuggestion!.hint.localizedCaseInsensitiveContains("Comeback"))

        let recommendation = AdaptiveOverloadRecommendation(
            kind: .holdOrReduce,
            targetWeightLb: 166.5,
            targetReps: 5,
            targetSets: 2,
            targetRPE: 7.0,
            headline: "Welcome back — ease in with a lighter comeback load.",
            factors: [AdaptiveFactor(source: .performance, summary: "Returning after 21-day break")],
            confidence: .medium,
            disclaimer: ReadinessDailyPlanAdjustment.medicalFooter
        )
        let pausedLive = ComebackSuggestionPresentation.adjustedSuggestion(
            advisorSuggestion: pausedSuggestion,
            comebackTier: .short,
            daysSinceLastPerformed: 21,
            lastWorkingWeightLb: 185,
            recommendation: recommendation,
            isScheduledDeload: false,
            consistencyLockActive: duringPause.lockActive
        )
        #expect(pausedLive?.weight == pausedSuggestion?.weight)
        #expect(pausedLive?.hint.localizedCaseInsensitiveContains("Comeback") == false)

        let afterExpiry = ConsistencyLockRuntime.liveProgressionProtection(
            completedWorkouts: [day(2026, 6, 7, hour: 18)],
            lastPerformed: day(2026, 6, 7),
            now: day(2026, 6, 29, hour: 9),
            calendar: calendar,
            store: store
        )
        #expect(!afterExpiry.lockActive)
        #expect(!afterExpiry.suppressesComeback)
        #expect(store.loadAll().first?.endedAt != nil)

        let expiredSuggestion = ProgressionAdvisor.suggest(
            for: compoundLog(),
            lastWorkingSets: compoundSets(),
            exerciseRole: .compound,
            daysSinceLastPerformed: 22,
            consistencyLockActive: afterExpiry.lockActive
        )
        #expect(expiredSuggestion != nil)
        #expect(expiredSuggestion!.weight <= 185 * 0.90)
        #expect(expiredSuggestion!.hint.localizedCaseInsensitiveContains("Comeback"))
    }

    @Test func workoutAutoResumeStopsLiveComebackSuppression() throws {
        let store = InMemoryConsistencyLockStore(calendar: calendar)
        _ = try store.start(
            reason: .travel,
            plannedEndDate: day(2026, 6, 28),
            note: nil,
            now: day(2026, 6, 8),
            calendar: calendar
        )
        let protection = ConsistencyLockRuntime.liveProgressionProtection(
            completedWorkouts: [day(2026, 6, 20, hour: 18)],
            lastPerformed: day(2026, 6, 20),
            now: day(2026, 6, 20, hour: 19),
            calendar: calendar,
            store: store
        )
        #expect(!protection.lockActive)
        #expect(store.activeLock(asOf: day(2026, 6, 20, hour: 19), calendar: calendar) == nil)
    }

    @Test func unpausedMissesStillDeload() {
        let suggestion = ProgressionAdvisor.suggest(
            for: compoundLog(),
            lastWorkingSets: compoundSets(),
            exerciseRole: .compound,
            consecutiveMissed: 2
        )
        #expect(suggestion != nil)
        #expect(suggestion!.weight < 185)
        #expect(suggestion!.hint.localizedCaseInsensitiveContains("missed"))
    }

    private func compoundLog() -> ExerciseLog {
        ExerciseLog(
            id: UUID(),
            workoutExercise: WorkoutExercise(
                id: UUID(),
                resolution: .concrete(ExerciseSnapshot(
                    exerciseId: UUID(),
                    nameAtTimeOfLog: "Bench Press"
                )),
                defaultRestTime: 180,
                recommendedSets: 3,
                recommendedReps: "5"
            ),
            loggedSets: []
        )
    }

    private func compoundSets() -> [LoggedSet] {
        [LoggedSet(id: UUID(), weight: 185, reps: 5, restTime: 180, timestamp: Date(), setType: .working, configuration: [:], dropSegments: [], rpe: 8)]
    }

    private func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) -> Date {
        var components = DateComponents()
        components.calendar = calendar
        components.timeZone = TimeZone(secondsFromGMT: 0)
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        return calendar.date(from: components)!
    }
}

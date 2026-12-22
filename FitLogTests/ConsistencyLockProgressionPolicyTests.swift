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

    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var components = DateComponents()
        components.calendar = calendar
        components.timeZone = TimeZone(secondsFromGMT: 0)
        components.year = year
        components.month = month
        components.day = day
        return calendar.date(from: components)!
    }
}

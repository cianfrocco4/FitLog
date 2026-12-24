//
//  ConsistencyLockPromptPolicyTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite(.serialized)
struct ConsistencyLockPromptPolicyTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2
        return calendar
    }

    @Test func zeroOrOneMissedPlannedDay_hidesPrompt() {
        #expect(
            ConsistencyLockPromptPolicy.shouldShowPrompt(
                missedDayKeys: [],
                isLockActive: false,
                dismissedDayKeys: nil
            ) == false
        )
        #expect(
            ConsistencyLockPromptPolicy.presentation(
                missedDayKeys: ["2026-12-22"],
                isLockActive: false,
                dismissedDayKeys: nil
            ).isVisible == false
        )
    }

    @Test func twoOrMoreMissedPlannedDays_showsPromptWhenLockIsOff() {
        let presentation = ConsistencyLockPromptPolicy.presentation(
            missedDayKeys: ["2026-12-21", "2026-12-22"],
            isLockActive: false,
            dismissedDayKeys: nil
        )
        #expect(presentation.isVisible)
        #expect(presentation.title.localizedCaseInsensitiveContains("streak"))
        #expect(presentation.actionTitle == ConsistencyLockPromptPolicy.actionTitle)
        #expect(presentation.subtitle.contains("2"))
    }

    @Test func activeConsistencyLock_hidesPrompt() {
        #expect(
            ConsistencyLockPromptPolicy.shouldShowPrompt(
                missedDayKeys: ["2026-12-21", "2026-12-22", "2026-12-23"],
                isLockActive: true,
                dismissedDayKeys: nil
            ) == false
        )
    }

    @Test func dismissal_staysHiddenForTheSameMissedWindow() {
        let missed = ["2026-12-21", "2026-12-22"]
        #expect(
            ConsistencyLockPromptPolicy.shouldShowPrompt(
                missedDayKeys: missed,
                isLockActive: false,
                dismissedDayKeys: Set(missed)
            ) == false
        )
        #expect(
            ConsistencyLockPromptPolicy.shouldShowPrompt(
                missedDayKeys: missed,
                isLockActive: false,
                dismissedDayKeys: Set(missed)
            ) == false
        )
    }

    @Test func newMissedDay_afterDismissal_canShowAgain() {
        #expect(
            ConsistencyLockPromptPolicy.shouldShowPrompt(
                missedDayKeys: ["2026-12-21", "2026-12-22", "2026-12-23"],
                isLockActive: false,
                dismissedDayKeys: ["2026-12-21", "2026-12-22"]
            )
        )
    }

    @Test func completingAWorkout_clearsPromptWhenMissesDropBelowThreshold() {
        let suite = "fitlog.tests.consistencyLock.prompt.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UserDefaultsConsistencyLockPromptStore(defaults: defaults)

        store.dismiss(dayKeys: ["2026-12-21", "2026-12-22"])
        #expect(store.dismissedDayKeys() == Set(["2026-12-21", "2026-12-22"]))

        store.clearIfResolved(missedDayKeys: ["2026-12-22"])
        #expect(store.dismissedDayKeys() == nil)
        #expect(
            ConsistencyLockPromptPolicy.shouldShowPrompt(
                missedDayKeys: ["2026-12-22"],
                isLockActive: false,
                dismissedDayKeys: store.dismissedDayKeys()
            ) == false
        )
    }

    @Test func missedDays_respectScheduleRestCompletionAndPausedDays() {
        let today = day(2026, 12, 24)
        let snapshots = [
            snapshot("2026-12-21", planned: true, completed: false, paused: false),
            snapshot("2026-12-22", planned: true, completed: true, paused: false),
            snapshot("2026-12-23", planned: true, completed: false, paused: true),
            snapshot("2026-12-20", planned: false, completed: false, paused: false),
            snapshot("2026-12-19", planned: true, completed: false, paused: false),
            snapshot("2026-12-24", planned: true, completed: false, paused: false)
        ]
        let missed = ConsistencyLockPromptPolicy.missedPlannedDayKeys(
            days: snapshots,
            now: today,
            calendar: calendar
        )
        #expect(missed == ["2026-12-19", "2026-12-21"])
    }

    @Test func lookback_crossesWeekBoundaryAndIgnoresToday() {
        let today = day(2026, 12, 21) // Monday
        let planned: Set<String> = ["2026-12-18", "2026-12-19"]
        let snapshots = ConsistencyLockPromptPolicy.lookbackSnapshots(
            now: today,
            calendar: calendar,
            schedule: { date in
                let key = TrainingProgramState.dayKey(for: date, calendar: self.calendar)
                return planned.contains(key) ? .workout(.workout(UUID())) : .rest
            },
            completedSessionDates: [],
            pausedDays: []
        )
        let missed = ConsistencyLockPromptPolicy.missedPlannedDayKeys(
            days: snapshots,
            now: today,
            calendar: calendar
        )
        #expect(missed == ["2026-12-18", "2026-12-19"])
        #expect(!snapshots.contains { calendar.isDate($0.date, inSameDayAs: today) })
    }

    @Test func promptStore_roundTripsDismissalWithoutNagging() {
        let suite = "fitlog.tests.consistencyLock.prompt.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = UserDefaultsConsistencyLockPromptStore(defaults: defaults)
        #expect(store.dismissedDayKeys() == nil)
        store.dismiss(dayKeys: ["2026-12-22", "2026-12-21"])
        let reloaded = UserDefaultsConsistencyLockPromptStore(defaults: defaults)
        #expect(reloaded.dismissedDayKeys() == Set(["2026-12-21", "2026-12-22"]))
        #expect(
            ConsistencyLockPromptPolicy.shouldShowPrompt(
                missedDayKeys: ["2026-12-21", "2026-12-22"],
                isLockActive: false,
                dismissedDayKeys: reloaded.dismissedDayKeys()
            ) == false
        )
    }

    private func snapshot(
        _ key: String,
        planned: Bool,
        completed: Bool,
        paused: Bool
    ) -> ConsistencyLockPromptDaySnapshot {
        ConsistencyLockPromptDaySnapshot(
            dayKey: key,
            date: TrainingProgramState.date(fromDayKey: key, calendar: calendar) ?? Date(),
            isPlannedWorkout: planned,
            hasCompletedWorkout: completed,
            isPaused: paused
        )
    }

    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? Date()
    }
}

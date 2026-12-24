//
//  CoachWeeklyCheckInStoreTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct CoachWeeklyCheckInStoreTests {
    @Test func dismiss_suppressesCurrentWeekAndNewWeekReenables() {
        let defaults = UserDefaults(suiteName: "fitlog.tests.weekly-check-in.\(UUID().uuidString)")!
        let store = UserDefaultsCoachWeeklyCheckInStore(defaults: defaults)

        #expect(store.isSettled(weekKey: "2026-W52") == false)
        store.markDismissed(weekKey: "2026-W52")
        #expect(store.isSettled(weekKey: "2026-W52"))
        #expect(store.record(for: "2026-W52")?.status == .dismissed)
        #expect(store.isSettled(weekKey: "2026-W53") == false)
    }

    @Test func apply_persistsAppliedStatusForThatWeekOnly() {
        let defaults = UserDefaults(suiteName: "fitlog.tests.weekly-check-in.\(UUID().uuidString)")!
        let store = UserDefaultsCoachWeeklyCheckInStore(defaults: defaults)

        store.markApplied(weekKey: "2026-W52")
        #expect(store.record(for: "2026-W52")?.status == .applied)
        #expect(store.isSettled(weekKey: "2026-W51") == false)
    }

    @Test func generatingCheckIn_doesNotWritePersistence() {
        let defaults = UserDefaults(suiteName: "fitlog.tests.weekly-check-in.\(UUID().uuidString)")!
        let store = UserDefaultsCoachWeeklyCheckInStore(defaults: defaults)
        let input = CoachWeeklyCheckInInput.empty()
        _ = CoachWeeklyCheckInEngine.checkIn(for: input)
        #expect(defaults.data(forKey: UserDefaultsCoachWeeklyCheckInStore.storageKey) == nil)
        #expect(store.isSettled(weekKey: input.weekKey) == false)
    }

    @Test func applyEngine_doesNotMutateUntilApplyAndWritesProgramDay() {
        let exerciseId = UUID()
        let original = CoachActionMutableState(
            mesocycleDays: [
                CoachActionMesocycleDayRecord(
                    dayIndex: 4,
                    dayKey: "2026-12-24",
                    dayName: "Thu",
                    focusLabel: "Push A",
                    exercises: [
                        CoachActionPrescription(
                            exerciseId: exerciseId,
                            exerciseName: "Bench Press",
                            sets: 3,
                            reps: "8-12"
                        )
                    ]
                )
            ]
        )
        let card = ValidatedCoachActionCard(
            id: UUID(),
            schemaVersion: 1,
            title: "Nudge Bench Press target",
            detail: "Add one rep.",
            payload: .applySessionAdjustment(
                ApplySessionAdjustmentPayload(
                    exerciseId: exerciseId,
                    targetReps: 13,
                    targetSets: 3,
                    reason: "Weekly check-in progression nudge"
                )
            ),
            diff: CoachActionDiff(
                beforeSummary: "Bench Press: 3 × 8-12",
                afterSummary: "Bench Press: 3 × 13",
                compactPill: "Bench Press: 3 × 8-12 → 3 × 13"
            ),
            state: .ready,
            applyToTemplate: false
        )

        #expect(original.mesocycleDays[0].exercises[0].reps == "8-12")
        let applied = try! #require(CoachWeeklyCheckInApplyEngine.apply(card, to: original))
        #expect(original.mesocycleDays[0].exercises[0].reps == "8-12")
        #expect(applied.mesocycleDays[0].exercises[0].reps == "13")
        #expect(applied.mesocycleDays[0].exercises[0].targetReps == 13)
    }

    @Test func applyEngine_ignoresDisabledCards() {
        let state = CoachActionMutableState()
        let card = ValidatedCoachActionCard(
            id: UUID(),
            schemaVersion: 1,
            title: "Ease next session volume",
            detail: "Trim one set.",
            payload: .editMesocycleDay(
                EditMesocycleDayPayload(
                    dayKey: "2026-12-24",
                    dayIndex: 4,
                    operation: .adjustVolume,
                    setDelta: -1
                )
            ),
            diff: nil,
            state: .disabled(reason: CoachActionValidator.createProgramReason),
            applyToTemplate: false
        )
        #expect(CoachWeeklyCheckInApplyEngine.apply(card, to: state) == nil)
    }
}

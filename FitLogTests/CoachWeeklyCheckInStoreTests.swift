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
        let applied = try! #require(
            CoachWeeklyCheckInApplyEngine.apply(card, to: original, targetDayKey: "2026-12-24")
        )
        #expect(original.mesocycleDays[0].exercises[0].reps == "8-12")
        #expect(applied.mesocycleDays[0].exercises[0].reps == "13")
        #expect(applied.mesocycleDays[0].exercises[0].targetReps == 13)
        #expect(applied.mesocycleDays[0].exercises[0].sets == 3)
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

    @Test func applyEngine_updatesProgramDayEvenWhenALiveSessionContainsTheLift() {
        let exerciseId = UUID()
        let original = CoachActionMutableState(
            activeSession: CoachActionSessionState(
                exercises: [
                    CoachActionPrescription(
                        exerciseId: exerciseId,
                        exerciseName: "Bench Press",
                        sets: 3,
                        reps: "8-12"
                    )
                ]
            ),
            mesocycleDays: [
                CoachActionMesocycleDayRecord(
                    dayIndex: 1,
                    dayKey: "2026-12-21",
                    dayName: "Mon",
                    focusLabel: "Push A",
                    exercises: [
                        CoachActionPrescription(
                            exerciseId: exerciseId,
                            exerciseName: "Bench Press",
                            sets: 4,
                            reps: "6-8"
                        )
                    ]
                ),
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
                    reason: "Weekly check-in progression nudge"
                )
            ),
            diff: nil,
            state: .ready,
            applyToTemplate: false
        )

        let applied = try! #require(
            CoachWeeklyCheckInApplyEngine.apply(card, to: original, targetDayKey: "2026-12-24")
        )
        #expect(applied.mesocycleDays[0].exercises[0].reps == "6-8")
        #expect(applied.mesocycleDays[1].exercises[0].reps == "13")
        #expect(applied.activeSession?.exercises[0].reps == "13")
    }

    @Test func applyEngine_limitationVolumeDoesNotCutOtherExercises() {
        let benchId = UUID()
        let flyId = UUID()
        let original = CoachActionMutableState(
            mesocycleDays: [
                CoachActionMesocycleDayRecord(
                    dayIndex: 4,
                    dayKey: "2026-12-24",
                    dayName: "Thu",
                    focusLabel: "Push A",
                    exercises: [
                        CoachActionPrescription(exerciseId: benchId, exerciseName: "Bench Press", sets: 3, reps: "8-12"),
                        CoachActionPrescription(exerciseId: flyId, exerciseName: "Cable Fly", sets: 3, reps: "12-15")
                    ]
                )
            ]
        )
        let card = ValidatedCoachActionCard(
            id: UUID(),
            schemaVersion: 1,
            title: "Ease Bench Press volume",
            detail: "Drop one set.",
            payload: .applySessionAdjustment(
                ApplySessionAdjustmentPayload(
                    exerciseId: benchId,
                    targetSets: 2,
                    reason: "Weekly check-in limitation volume"
                )
            ),
            diff: nil,
            state: .ready,
            applyToTemplate: false
        )
        let applied = try! #require(
            CoachWeeklyCheckInApplyEngine.apply(card, to: original, targetDayKey: "2026-12-24")
        )
        #expect(applied.mesocycleDays[0].exercises[0].sets == 2)
        #expect(applied.mesocycleDays[0].exercises[1].sets == 3)
    }
}

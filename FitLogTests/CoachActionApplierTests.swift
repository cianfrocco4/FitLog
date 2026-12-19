//
//  CoachActionApplierTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct CoachActionApplierTests {
    private let ohpId = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    private let lateralId = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
    private let benchId = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!

    @Test func swapExerciseUndoRestoresExactState() {
        var applier = CoachActionApplier()
        let original = baseState()
        let card = swapCard()
        let applied = applier.apply(card, to: original)

        #expect(applied.activeSession?.exercises.first?.exerciseId == lateralId)
        #expect(applied.activeSession?.exercises.first?.exerciseName == "Seated DB Lateral Raise")
        #expect(applied.activeSession?.exercises.first?.sets == 3)
        #expect(applied.activeSession?.exercises.first?.reps == "10–12")
        #expect(applied.template == original.template)
        #expect(applier.snapshot(for: card.id)?.previousState == original)

        let undone = applier.undo(card.id, in: applied)
        #expect(undone == original)
    }

    @Test func sessionAdjustmentLeavesTemplateUntouchedWhenApplyToTemplateFalse() {
        var applier = CoachActionApplier()
        let original = baseState()
        let card = adjustmentCard(applyToTemplate: false, weight: 165, sets: 2)
        let applied = applier.apply(card, to: original)

        let sessionBench = applied.activeSession?.exercises.first(where: { $0.exerciseId == benchId })
        #expect(sessionBench?.targetWeightLb == 165)
        #expect(sessionBench?.sets == 2)
        #expect(sessionBench?.targetReps == 8)
        #expect(applied.template == original.template)

        let undone = applier.undo(card.id, in: applied)
        #expect(undone == original)
    }

    @Test func sessionAdjustmentUpdatesTemplateWhenRequestedAndUndoRestores() {
        var applier = CoachActionApplier()
        let original = baseState()
        let card = adjustmentCard(applyToTemplate: true, weight: 175, sets: 3)
        let applied = applier.apply(card, to: original)

        #expect(applied.activeSession?.exercises.first(where: { $0.exerciseId == benchId })?.targetWeightLb == 175)
        #expect(applied.template?.exercises.first(where: { $0.exerciseId == benchId })?.targetWeightLb == 175)
        #expect(applied.template?.exercises.first(where: { $0.exerciseId == benchId })?.sets == 3)

        let undone = applier.undo(card.id, in: applied)
        #expect(undone == original)
    }

    @Test func mesocycleOperationsUndoExactly() {
        var applier = CoachActionApplier()
        let original = baseState()

        let rest = mesocycleCard(EditMesocycleDayPayload(dayIndex: 4, operation: .setRestDay))
        let rested = applier.apply(rest, to: original)
        #expect(rested.mesocycleDays.first(where: { $0.dayIndex == 4 })?.isRestDay == true)
        #expect(rested.mesocycleDays.first(where: { $0.dayIndex == 4 })?.focusLabel == "Rest Day")
        #expect(applier.undo(rest.id, in: rested) == original)

        let rename = mesocycleCard(
            EditMesocycleDayPayload(dayIndex: 1, operation: .renameFocus, newFocusLabel: "Upper Strength")
        )
        let renamed = applier.apply(rename, to: original)
        #expect(renamed.mesocycleDays.first(where: { $0.dayIndex == 1 })?.focusLabel == "Upper Strength")
        #expect(applier.undo(rename.id, in: renamed) == original)

        let volume = mesocycleCard(
            EditMesocycleDayPayload(dayIndex: 1, operation: .adjustVolume, setDelta: -3)
        )
        let volumed = applier.apply(volume, to: original)
        #expect(volumed.mesocycleDays.first(where: { $0.dayIndex == 1 })?.exercises.first?.sets == 1)
        #expect(volumed.template == original.template)
        #expect(applier.undo(volume.id, in: volumed) == original)

        let swap = mesocycleCard(
            EditMesocycleDayPayload(dayIndex: 1, operation: .swapDays, swapWithDayIndex: 5)
        )
        let swapped = applier.apply(swap, to: original)
        #expect(swapped.mesocycleDays.first(where: { $0.dayIndex == 1 })?.focusLabel == "Pull")
        #expect(swapped.mesocycleDays.first(where: { $0.dayIndex == 5 })?.focusLabel == "Push")
        #expect(swapped.mesocycleDays.first(where: { $0.dayIndex == 1 })?.dayName == "Mon")
        #expect(applier.undo(swap.id, in: swapped) == original)
    }

    @Test func applyIsIdempotentAndUndoWithoutSnapshotIsSafe() {
        var applier = CoachActionApplier()
        let original = baseState()
        let card = swapCard()
        let first = applier.apply(card, to: original)
        let second = applier.apply(card, to: first)
        #expect(second == first)
        #expect(second.activeSession?.exercises.first?.exerciseId == lateralId)

        let missing = applier.undo(UUID(), in: first)
        #expect(missing == first)

        let undone = applier.undo(card.id, in: first)
        #expect(undone == original)
        let undoAgain = applier.undo(card.id, in: undone)
        #expect(undoAgain == original)
    }

    @Test func undoOfEarlierCardDoesNotDiscardLaterApply() {
        var applier = CoachActionApplier()
        let original = baseState()
        let swap = swapCard()
        let adjust = adjustmentCard(applyToTemplate: false, weight: 165, sets: 2)

        let afterSwap = applier.apply(swap, to: original)
        let afterAdjust = applier.apply(adjust, to: afterSwap)
        #expect(afterAdjust.activeSession?.exercises.first?.exerciseId == lateralId)
        #expect(afterAdjust.activeSession?.exercises.first(where: { $0.exerciseId == benchId })?.targetWeightLb == 165)

        let ignoredEarlierUndo = applier.undo(swap.id, in: afterAdjust)
        #expect(ignoredEarlierUndo == afterAdjust)

        let afterUndoAdjust = applier.undo(adjust.id, in: afterAdjust)
        #expect(afterUndoAdjust == afterSwap)
        let restored = applier.undo(swap.id, in: afterUndoAdjust)
        #expect(restored == original)
    }

    @Test func navigationApplyDoesNotBlockUndoOfEarlierMutation() {
        var applier = CoachActionApplier()
        let original = baseState()
        let swap = swapCard()
        let navigation = ValidatedCoachActionCard(
            id: UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000099")!,
            schemaVersion: 1,
            title: "Open program builder",
            detail: "",
            payload: .navigation(.openProgramBuilder),
            diff: nil,
            state: .ready,
            applyToTemplate: false,
            prefill: "Upper/Lower 4x"
        )

        let afterSwap = applier.apply(swap, to: original)
        let afterNavigation = applier.apply(navigation, to: afterSwap)
        #expect(afterNavigation == afterSwap)
        #expect(applier.snapshot(for: navigation.id) == nil)

        let undone = applier.undo(swap.id, in: afterNavigation)
        #expect(undone == original)
    }

    @Test func disabledCardDoesNotMutateStateOrCaptureSnapshot() {
        var applier = CoachActionApplier()
        let original = baseState()
        var card = swapCard()
        card.state = .disabled(reason: "Start a workout to apply")
        let result = applier.apply(card, to: original)
        #expect(result == original)
        #expect(applier.snapshot(for: card.id) == nil)
    }

    // MARK: - Fixtures

    private func swapCard() -> ValidatedCoachActionCard {
        ValidatedCoachActionCard(
            id: UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000001")!,
            schemaVersion: 1,
            title: "Swap OHP",
            detail: "",
            payload: .swapExercise(
                SwapExercisePayload(
                    targetScope: .activeSession,
                    fromExerciseId: ohpId,
                    toExerciseId: lateralId,
                    preservePrescription: true
                )
            ),
            diff: nil,
            state: .ready,
            applyToTemplate: false
        )
    }

    private func adjustmentCard(applyToTemplate: Bool, weight: Double, sets: Int) -> ValidatedCoachActionCard {
        ValidatedCoachActionCard(
            id: UUID(uuidString: applyToTemplate
                     ? "AAAAAAAA-0000-0000-0000-000000000003"
                     : "AAAAAAAA-0000-0000-0000-000000000002")!,
            schemaVersion: 1,
            title: "Adjust bench",
            detail: "",
            payload: .applySessionAdjustment(
                ApplySessionAdjustmentPayload(
                    exerciseId: benchId,
                    targetWeightLb: weight,
                    targetReps: 8,
                    targetSets: sets,
                    targetRPE: 7.5,
                    applyToTemplate: applyToTemplate,
                    reason: "Last set RPE ran high"
                )
            ),
            diff: nil,
            state: .ready,
            applyToTemplate: applyToTemplate
        )
    }

    private func mesocycleCard(_ payload: EditMesocycleDayPayload) -> ValidatedCoachActionCard {
        ValidatedCoachActionCard(
            id: UUID(),
            schemaVersion: 1,
            title: "Edit day",
            detail: "",
            payload: .editMesocycleDay(payload),
            diff: nil,
            state: .ready,
            applyToTemplate: payload.applyToTemplate
        )
    }

    private func baseState() -> CoachActionMutableState {
        let ohp = CoachActionPrescription(
            exerciseId: ohpId,
            exerciseName: "Barbell OHP",
            sets: 3,
            reps: "10–12",
            targetWeightLb: 95,
            targetReps: 10
        )
        let bench = CoachActionPrescription(
            exerciseId: benchId,
            exerciseName: "Bench Press",
            sets: 3,
            reps: "8",
            targetWeightLb: 185,
            targetReps: 8,
            targetRPE: 8
        )
        return CoachActionMutableState(
            activeSession: CoachActionSessionState(exercises: [ohp, bench]),
            todayWorkout: CoachActionSessionState(exercises: [ohp, bench]),
            template: CoachActionTemplateState(exercises: [ohp, bench]),
            mesocycleDays: [
                CoachActionMesocycleDayRecord(
                    dayIndex: 1,
                    dayName: "Mon",
                    focusLabel: "Push",
                    exercises: [
                        CoachActionPrescription(exerciseId: benchId, exerciseName: "Bench Press", sets: 3, reps: "8")
                    ]
                ),
                CoachActionMesocycleDayRecord(
                    dayIndex: 4,
                    dayKey: "2026-12-17",
                    dayName: "Thu",
                    focusLabel: "Legs",
                    exercises: [
                        CoachActionPrescription(exerciseId: ohpId, exerciseName: "Barbell OHP", sets: 4, reps: "8")
                    ]
                ),
                CoachActionMesocycleDayRecord(
                    dayIndex: 5,
                    dayName: "Fri",
                    focusLabel: "Pull",
                    exercises: [
                        CoachActionPrescription(exerciseId: lateralId, exerciseName: "Seated DB Lateral Raise", sets: 3, reps: "12")
                    ]
                ),
            ],
            exerciseNamesById: [
                ohpId: "Barbell OHP",
                lateralId: "Seated DB Lateral Raise",
                benchId: "Bench Press",
            ]
        )
    }
}

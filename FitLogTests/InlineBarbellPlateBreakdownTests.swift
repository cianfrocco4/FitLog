//
//  InlineBarbellPlateBreakdownTests.swift
//  FitLogTests
//

import Testing
@testable import FitLog

@Suite struct InlineBarbellPlateBreakdownTests {
    @Test func barbellBreakdown_formatsBarAndPerSidePlates() {
        #expect(
            InlineBarbellPlateBreakdown.line(
                isBarbell: true,
                enteredWeight: 95,
                unit: .pounds
            ) == "45 lb bar + 25 per side"
        )
        #expect(
            InlineBarbellPlateBreakdown.line(
                isBarbell: true,
                enteredWeight: 45,
                unit: .pounds
            ) == "45 lb bar"
        )
        #expect(
            InlineBarbellPlateBreakdown.line(
                isBarbell: true,
                enteredWeight: 60,
                unit: .kilograms
            ) == "20 kg bar + 20 per side"
        )
        #expect(
            InlineBarbellPlateBreakdown.line(
                isBarbell: false,
                enteredWeight: 95,
                unit: .pounds
            ) == nil
        )
        #expect(
            InlineBarbellPlateBreakdown.line(
                isBarbell: true,
                enteredWeight: 35,
                unit: .pounds
            ) == nil
        )
    }

    @Test func keyboardAccessory_switchesBetweenWeightAndReps() {
        let weight = ActiveWorkoutKeyboardAccessoryPresentation.make(
            focusKind: .weight,
            effortStyle: .rir,
            weightIncrement: 5,
            isBarbell: true
        )
        #expect(weight.showsPlates)
        #expect(weight.showsWeightIncrements)
        #expect(weight.showsNext)
        #expect(!weight.showsLogSet)
        #expect(!weight.showsEffort)
        #expect(weight.weightIncrement == 5)
        #expect(weight.minimumContrastRatio == 4.5)
        #expect(weight.minimumHitTarget == 44)

        let reps = ActiveWorkoutKeyboardAccessoryPresentation.make(
            focusKind: .reps,
            effortStyle: .rir,
            weightIncrement: 5,
            isBarbell: true
        )
        #expect(!reps.showsPlates)
        #expect(reps.showsEffort)
        #expect(reps.effortLabel == "RIR")
        #expect(reps.showsRepIncrements)
        #expect(reps.showsLogSet)
        #expect(!reps.showsNext)

        let rpe = ActiveWorkoutKeyboardAccessoryPresentation.make(
            focusKind: .reps,
            effortStyle: .rpe,
            weightIncrement: 2.5,
            isBarbell: false
        )
        #expect(rpe.effortLabel == "RPE")

        let editing = ActiveWorkoutKeyboardAccessoryPresentation.make(
            focusKind: .reps,
            effortStyle: .rir,
            weightIncrement: 5,
            isBarbell: true,
            isEditing: true
        )
        #expect(editing.showsRepIncrements)
        #expect(!editing.showsLogSet)
        #expect(!editing.showsEffort)
    }
}

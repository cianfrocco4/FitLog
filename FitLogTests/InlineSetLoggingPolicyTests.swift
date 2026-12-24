//
//  InlineSetLoggingPolicyTests.swift
//  FitLogTests
//
//  Real-behavior coverage for 1-tap inline completion, steppers, set-type
//  cycling, progression target cues, and unilateral Prev fallback.
//

import Foundation
import Testing
@testable import FitLog

struct InlineSetLoggingPolicyTests {

    // MARK: - 1-tap completion

    @Test func completion_usesExplicitDraftEditsOverPrevious() {
        let draft = InlineSetCompletionDraft(
            displayWeight: 140,
            reps: 6,
            leftDisplayWeight: 0,
            leftReps: 0,
            rightDisplayWeight: 0,
            rightReps: 0,
            isUnilateral: false,
            bodyweightMode: false,
            setType: .working
        )
        let previous = InlineSetPrevFallback(
            storedPounds: 135,
            reps: 8,
            setType: .working,
            unilateral: nil
        )

        let resolution = InlineSetCompletionPolicy.resolve(
            draft: draft,
            previous: previous,
            unit: .pounds
        )

        #expect(resolution?.source == .draft)
        #expect(resolution?.draft.displayWeight == 140)
        #expect(resolution?.draft.reps == 6)
    }

    @Test func completion_fallsBackToPreviousWhenDraftRepsAreEmpty() {
        let draft = InlineSetCompletionDraft(
            displayWeight: 0,
            reps: 0,
            leftDisplayWeight: 0,
            leftReps: 0,
            rightDisplayWeight: 0,
            rightReps: 0,
            isUnilateral: false,
            bodyweightMode: false,
            setType: .working
        )
        let previous = InlineSetPrevFallback(
            storedPounds: 135,
            reps: 8,
            setType: .working,
            unilateral: nil
        )

        let resolution = InlineSetCompletionPolicy.resolve(
            draft: draft,
            previous: previous,
            unit: .pounds
        )

        #expect(resolution?.source == .previous)
        #expect(resolution?.draft.displayWeight == 135)
        #expect(resolution?.draft.reps == 8)
        #expect(InlineSetCompletionPolicy.canComplete(draft: draft, previous: previous))
    }

    @Test func completion_previousFallbackKeepsChosenSetType() {
        var draft = emptyDraft()
        draft.setType = .amrap
        draft.setTypeIsExplicit = true
        let previous = InlineSetPrevFallback(
            storedPounds: 135,
            reps: 8,
            setType: .working,
            unilateral: nil
        )
        let resolution = InlineSetCompletionPolicy.resolve(
            draft: draft,
            previous: previous,
            unit: .pounds
        )
        #expect(resolution?.source == .previous)
        #expect(resolution?.draft.setType == .amrap)
        #expect(resolution?.draft.reps == 8)
    }

    @Test func completion_defaultWorkingInheritsPreviousTimedHold() {
        let draft = emptyDraft()
        let previous = InlineSetPrevFallback(
            storedPounds: 0,
            reps: 90,
            setType: .timed,
            unilateral: nil
        )
        let resolution = InlineSetCompletionPolicy.resolve(
            draft: draft,
            previous: previous,
            unit: .pounds
        )
        #expect(resolution?.source == .previous)
        #expect(resolution?.draft.setType == .timed)
        #expect(resolution?.draft.reps == 90)
    }

    @Test func completion_explicitWorkingChoiceIsNotOverwrittenByPreviousType() {
        var draft = emptyDraft()
        draft.setType = .working
        draft.setTypeIsExplicit = true
        let previous = InlineSetPrevFallback(
            storedPounds: 0,
            reps: 90,
            setType: .timed,
            unilateral: nil
        )
        let resolution = InlineSetCompletionPolicy.resolve(
            draft: draft,
            previous: previous,
            unit: .pounds
        )
        #expect(resolution?.draft.setType == .working)
        #expect(resolution?.draft.reps == 50)
    }

    @Test func completion_templateTimedTypeSurvivesEmptyPrevFallback() {
        var draft = emptyDraft()
        draft.setType = .timed
        draft.setTypeIsExplicit = false
        let previous = InlineSetPrevFallback(
            storedPounds: 135,
            reps: 8,
            setType: .working,
            unilateral: nil
        )
        let resolution = InlineSetCompletionPolicy.resolve(
            draft: draft,
            previous: previous,
            unit: .pounds
        )
        #expect(resolution?.draft.setType == .timed)
        #expect(resolution?.draft.reps == 8)
    }

    @Test func completion_zeroLoadPreviousDoesNotForceBodyweightMode() {
        let draft = emptyDraft()
        let previous = InlineSetPrevFallback(
            storedPounds: 0,
            reps: 12,
            setType: .working,
            unilateral: nil
        )
        let resolution = InlineSetCompletionPolicy.resolve(
            draft: draft,
            previous: previous,
            unit: .pounds
        )
        #expect(resolution?.source == .previous)
        #expect(resolution?.draft.bodyweightMode == false)
        #expect(resolution?.draft.displayWeight == 0)
        #expect(resolution?.draft.reps == 12)
    }

    @Test func completion_assistedPreviousKeepsBodyweightMode() {
        let draft = emptyDraft()
        let previous = InlineSetPrevFallback(
            storedPounds: -40,
            reps: 6,
            setType: .working,
            unilateral: nil
        )
        let resolution = InlineSetCompletionPolicy.resolve(
            draft: draft,
            previous: previous,
            unit: .pounds
        )
        #expect(resolution?.draft.bodyweightMode == true)
        #expect(resolution?.draft.displayWeight == -40)
    }

    @Test func completion_disabledWhenDraftAndPreviousAreEmpty() {
        let draft = InlineSetCompletionDraft(
            displayWeight: 0,
            reps: 0,
            leftDisplayWeight: 0,
            leftReps: 0,
            rightDisplayWeight: 0,
            rightReps: 0,
            isUnilateral: false,
            bodyweightMode: false,
            setType: .working
        )
        #expect(InlineSetCompletionPolicy.resolve(draft: draft, previous: nil, unit: .pounds) == nil)
        #expect(!InlineSetCompletionPolicy.canComplete(draft: draft, previous: nil))
    }

    @Test func completion_previousFallbackConvertsKilograms() {
        let stored = WeightStoreConversion.storedPounds(displayValue: 60, unit: .kilograms)
        let draft = emptyDraft()
        let previous = InlineSetPrevFallback(
            storedPounds: stored,
            reps: 5,
            setType: .working,
            unilateral: nil
        )
        let resolution = InlineSetCompletionPolicy.resolve(
            draft: draft,
            previous: previous,
            unit: .kilograms
        )
        #expect(resolution?.source == .previous)
        #expect(abs((resolution?.draft.displayWeight ?? 0) - 60) < 0.05)
        #expect(resolution?.draft.reps == 5)
    }

    // MARK: - Steppers

    @Test func stepper_poundIncrementsAndClampsAtZero() {
        #expect(InlineSetStepperMath.smallWeightStep(unit: .pounds) == 2.5)
        #expect(InlineSetStepperMath.largeWeightStep(unit: .pounds) == 5.0)
        #expect(InlineSetStepperMath.adjustedWeight(135, delta: 2.5, unit: .pounds) == 137.5)
        #expect(InlineSetStepperMath.adjustedWeight(135, delta: -5, unit: .pounds) == 130)
        #expect(InlineSetStepperMath.adjustedWeight(2.5, delta: -5, unit: .pounds) == 0)
        #expect(InlineSetStepperMath.adjustedWeight(0, delta: -2.5, unit: .pounds) == 0)
    }

    @Test func stepper_kilogramIncrementsAndClampsAtZero() {
        #expect(InlineSetStepperMath.smallWeightStep(unit: .kilograms) == 1.25)
        #expect(InlineSetStepperMath.largeWeightStep(unit: .kilograms) == 2.5)
        #expect(InlineSetStepperMath.adjustedWeight(60, delta: 1.25, unit: .kilograms) == 61.25)
        #expect(InlineSetStepperMath.adjustedWeight(60, delta: -2.5, unit: .kilograms) == 57.5)
        #expect(InlineSetStepperMath.adjustedWeight(1.25, delta: -2.5, unit: .kilograms) == 0)
    }

    @Test func stepper_repsStayWithinZeroAndFifty() {
        #expect(InlineSetStepperMath.adjustedReps(8, delta: 1) == 9)
        #expect(InlineSetStepperMath.adjustedReps(8, delta: -1) == 7)
        #expect(InlineSetStepperMath.adjustedReps(0, delta: -1) == 0)
        #expect(InlineSetStepperMath.adjustedReps(50, delta: 1) == 50)
    }

    @Test func stepper_timedHoldsAreNotClampedToFiftySeconds() {
        #expect(InlineSetStepperMath.adjustedReps(90, delta: 1, setType: .timed) == 91)
        #expect(InlineSetStepperMath.adjustedReps(90, delta: -1, setType: .timed) == 89)
        #expect(InlineSetStepperMath.adjustedReps(90, delta: 0, setType: .working) == 50)
        #expect(InlineSetStepperMath.adjustedReps(3_600, delta: 1, setType: .timed) == 3_600)
    }

    // MARK: - Set-type cycle

    @Test func setTypeCycle_walksStrengthTypesAndWraps() {
        #expect(WorkoutSetTypeCycle.next(after: .working, dropSetEnabled: true) == .warmup)
        #expect(WorkoutSetTypeCycle.next(after: .warmup, dropSetEnabled: true) == .dropSet)
        #expect(WorkoutSetTypeCycle.next(after: .dropSet, dropSetEnabled: true) == .failure)
        #expect(WorkoutSetTypeCycle.next(after: .failure, dropSetEnabled: true) == .amrap)
        #expect(WorkoutSetTypeCycle.next(after: .amrap, dropSetEnabled: true) == .timed)
        #expect(WorkoutSetTypeCycle.next(after: .timed, dropSetEnabled: true) == .working)
    }

    @Test func setTypeCycle_skipsDropUntilASetExistsAndWraps() {
        #expect(WorkoutSetTypeCycle.next(after: .warmup, dropSetEnabled: false) == .failure)
        #expect(WorkoutSetTypeCycle.next(after: .timed, dropSetEnabled: false) == .working)
        #expect(!WorkoutSetTypeCycle.cycleTypes(dropSetEnabled: false).contains(.dropSet))
        #expect(WorkoutSetTypeCycle.rowBadge(for: .working) == "Work")
        #expect(WorkoutSetTypeCycle.rowBadge(for: .warmup) == "W")
    }

    // MARK: - Progression target cue

    @Test func targetCue_formatsSetsRepsAndLoad() {
        let cue = ProgressionTargetCuePresentation.cue(
            recommendedSets: 3,
            recommendedReps: "8",
            suggestion: InlineProgressionTarget(weight: 135, reps: 8, rpe: nil, hint: "Hold"),
            lastWorkingWeightLb: 135,
            lastWorkingReps: 8,
            unit: .pounds,
            limitationMatch: .none,
            consistencyLockPaused: false,
            isCardio: false
        )
        #expect(cue?.line == "Target: 3×8 @ 135 lb")
        #expect(cue?.isPaused == false)
        #expect(cue?.isLimited == false)
    }

    @Test func targetCue_usesEquipmentSnappedSuggestionWithoutInventingAJump() {
        let bench = Exercise(
            id: UUID(),
            name: "Barbell Bench Press",
            description: "barbell",
            targetedMuscles: [.chest]
        )
        let snapped = EquipmentLoadIncrementResolver.snapStoredPounds(
            137,
            exercise: bench,
            unit: .pounds,
            configuration: .default,
            mode: .nearest,
            currentWeightLb: 135,
            increaseEarned: true
        )
        let cue = ProgressionTargetCuePresentation.cue(
            recommendedSets: 3,
            recommendedReps: "8",
            suggestion: InlineProgressionTarget(weight: snapped, reps: 8, rpe: 8, hint: "Linear"),
            lastWorkingWeightLb: 135,
            lastWorkingReps: 8,
            unit: .pounds,
            limitationMatch: .none,
            consistencyLockPaused: false,
            isCardio: false
        )
        let display = WeightStoreConversion.displayValue(storedPounds: snapped, unit: .pounds)
        #expect(cue?.line == "Target: 3×8 @ \(WeightStoreConversion.formatPlateDisplay(display)) lb")
        #expect(snapped >= 135)
        #expect(snapped <= 140)
    }

    @Test func targetCue_limitationAvoidSuppressesLoadTarget() {
        let cue = ProgressionTargetCuePresentation.cue(
            recommendedSets: 3,
            recommendedReps: "8",
            suggestion: InlineProgressionTarget(weight: 185, reps: 5, rpe: nil, hint: "Push"),
            lastWorkingWeightLb: 185,
            lastWorkingReps: 5,
            unit: .pounds,
            limitationMatch: .avoid(regions: []),
            consistencyLockPaused: false,
            isCardio: false
        )
        #expect(cue?.line == "Limited · skip or swap")
        #expect(cue?.isLimited == true)
    }

    @Test func targetCue_limitationCapNeverShowsIncreaseAboveLastLoad() {
        let cue = ProgressionTargetCuePresentation.cue(
            recommendedSets: 3,
            recommendedReps: "8",
            suggestion: InlineProgressionTarget(weight: 145, reps: 8, rpe: nil, hint: "Add"),
            lastWorkingWeightLb: 135,
            lastWorkingReps: 8,
            unit: .pounds,
            limitationMatch: .modifyCapLoad(regions: []),
            consistencyLockPaused: false,
            isCardio: false
        )
        #expect(cue?.line == "Limited · Target: 3×8 @ 135 lb")
        #expect(cue?.isLimited == true)
    }

    @Test func targetCue_consistencyLockPauseHoldsLastLoad() {
        let cue = ProgressionTargetCuePresentation.cue(
            recommendedSets: 3,
            recommendedReps: "8",
            suggestion: InlineProgressionTarget(weight: 140, reps: 8, rpe: nil, hint: "Add"),
            lastWorkingWeightLb: 135,
            lastWorkingReps: 8,
            unit: .pounds,
            limitationMatch: .none,
            consistencyLockPaused: true,
            isCardio: false
        )
        #expect(cue?.line == "Paused · Target: 3×8 @ 135 lb")
        #expect(cue?.isPaused == true)
        #expect(cue?.line.contains("140") == false)
    }

    @Test func targetCue_limitationCapUsesProvidedTopSetBaseline() {
        let cue = ProgressionTargetCuePresentation.cue(
            recommendedSets: 3,
            recommendedReps: "8",
            suggestion: InlineProgressionTarget(weight: 145, reps: 8, rpe: nil, hint: "Add"),
            lastWorkingWeightLb: 155,
            lastWorkingReps: 6,
            unit: .pounds,
            limitationMatch: .modifyCapLoad(regions: []),
            consistencyLockPaused: false,
            isCardio: false
        )
        #expect(cue?.line == "Limited · Target: 3×8 @ 145 lb")
    }

    @Test func targetCue_hidesForCardio() {
        let cue = ProgressionTargetCuePresentation.cue(
            recommendedSets: 1,
            recommendedReps: "",
            suggestion: nil,
            lastWorkingWeightLb: nil,
            lastWorkingReps: nil,
            unit: .pounds,
            limitationMatch: .none,
            consistencyLockPaused: false,
            isCardio: true
        )
        #expect(cue == nil)
    }

    // MARK: - Unilateral

    @Test func completion_unilateralDraftWinsWhenEitherSideHasReps() {
        var draft = emptyDraft()
        draft.isUnilateral = true
        draft.leftReps = 8
        draft.leftDisplayWeight = 40
        draft.rightReps = 0
        let previous = InlineSetPrevFallback(
            storedPounds: 35,
            reps: 10,
            setType: .working,
            unilateral: UnilateralSetEntry(leftWeight: 35, leftReps: 10, rightWeight: 35, rightReps: 10)
        )
        let resolution = InlineSetCompletionPolicy.resolve(
            draft: draft,
            previous: previous,
            unit: .pounds
        )
        #expect(resolution?.source == .draft)
        #expect(resolution?.draft.leftReps == 8)
        #expect(resolution?.draft.rightReps == 0)
    }

    @Test func completion_unilateralFallsBackToPreviousLeftRight() {
        var draft = emptyDraft()
        draft.isUnilateral = true
        let previous = InlineSetPrevFallback(
            storedPounds: 40,
            reps: 10,
            setType: .working,
            unilateral: UnilateralSetEntry(leftWeight: 40, leftReps: 10, rightWeight: 35, rightReps: 9)
        )
        let resolution = InlineSetCompletionPolicy.resolve(
            draft: draft,
            previous: previous,
            unit: .pounds
        )
        #expect(resolution?.source == .previous)
        #expect(resolution?.draft.leftDisplayWeight == 40)
        #expect(resolution?.draft.leftReps == 10)
        #expect(resolution?.draft.rightDisplayWeight == 35)
        #expect(resolution?.draft.rightReps == 9)
        #expect(InlineSetCompletionPolicy.canComplete(draft: draft, previous: previous))
    }

    @Test @MainActor func draftMutations_applyPreviousFallbackOntoStore() {
        let store = SetEntryDraftStore()
        let logId = UUID()
        store.repsByLogId[logId] = 0
        store.weightByLogId[logId] = 0
        let resolution = InlineSetCompletionResolution(
            draft: InlineSetCompletionDraft(
                displayWeight: 135,
                reps: 8,
                leftDisplayWeight: 0,
                leftReps: 0,
                rightDisplayWeight: 0,
                rightReps: 0,
                isUnilateral: false,
                bodyweightMode: false,
                setType: .working
            ),
            source: .previous
        )
        InlineSetDraftMutations.apply(
            resolution: resolution,
            to: store,
            logId: logId,
            formatWeight: { $0 == 0 ? "" : WeightStoreConversion.formatPlateDisplay($0) },
            formatReps: { $0 == 0 ? "" : "\($0)" }
        )
        #expect(store.weightByLogId[logId] == 135)
        #expect(store.repsByLogId[logId] == 8)
        #expect(store.repsTextByLogId[logId] == "8")
    }

    @Test func previousFallback_readsUnilateralLoggedSet() {
        let set = LoggedSet(
            id: UUID(),
            weight: 40,
            reps: 10,
            restTime: 90,
            timestamp: Date(),
            setType: .working,
            unilateral: UnilateralSetEntry(leftWeight: 40, leftReps: 10, rightWeight: 30, rightReps: 8)
        )
        let fallback = InlineSetCompletionPolicy.previousFallback(from: set)
        #expect(fallback?.unilateral?.leftReps == 10)
        #expect(fallback?.unilateral?.rightWeight == 30)
        #expect(fallback?.reps == 10)
    }

    private func emptyDraft() -> InlineSetCompletionDraft {
        InlineSetCompletionDraft(
            displayWeight: 0,
            reps: 0,
            leftDisplayWeight: 0,
            leftReps: 0,
            rightDisplayWeight: 0,
            rightReps: 0,
            isUnilateral: false,
            bodyweightMode: false,
            setType: .working
        )
    }
}

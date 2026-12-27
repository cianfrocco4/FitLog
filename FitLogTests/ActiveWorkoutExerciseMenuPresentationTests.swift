//
//  ActiveWorkoutExerciseMenuPresentationTests.swift
//  FitLogTests
//

import Testing
@testable import FitLog

@Suite struct ActiveWorkoutExerciseMenuPresentationTests {
    @Test func consolidatedMenu_includesSwapSkipRepeatWarmupSupersetRestAndCompletion() {
        let presentation = ActiveWorkoutExerciseMenuPresentation.make(
            exerciseName: "Barbell Bench Press",
            isCompleted: false
        )

        #expect(presentation.actions == ActiveWorkoutExerciseMenuPresentation.requiredActions)
        #expect(presentation.title(for: .swap) == "Swap")
        #expect(presentation.title(for: .skip) == "Skip")
        #expect(presentation.title(for: .repeatLast) == "Repeat last")
        #expect(presentation.title(for: .warmup) == "Warm-up")
        #expect(presentation.title(for: .superset) == "Superset")
        #expect(presentation.title(for: .rest) == "Rest")
        #expect(presentation.title(for: .completion) == "Done")
        #expect(presentation.overflowAccessibilityLabel == "More actions for Barbell Bench Press")
        #expect(presentation.hitTarget == 44)
    }

    @Test func completedExercise_usesUndoDoneAsCompletionAction() {
        let presentation = ActiveWorkoutExerciseMenuPresentation.make(
            exerciseName: "Barbell Bench Press",
            isCompleted: true
        )
        #expect(presentation.title(for: .completion) == "Undo done")
        #expect(presentation.actions.contains(.completion))
    }
}

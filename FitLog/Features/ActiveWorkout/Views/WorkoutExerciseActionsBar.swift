//
//  WorkoutExerciseActionsBar.swift
//  FitLog
//
//  Focused-exercise overflow beside the exercise title. Seven concise
//  items; deeper setup opens Exercise options.
//

import SwiftUI

struct WorkoutExerciseActionsBar: View {
    let exerciseName: String
    let canRepeatLastSet: Bool
    var showsWarmupButton: Bool = false
    var warmupEnabled: Bool = true
    var warmupDisabledHint: String = "Warm-up sets need a loaded working weight"
    var showsSupersetButton: Bool = true
    var isPairedInSuperset: Bool = false
    let onSwap: () -> Void
    let onSkip: () -> Void
    let onRepeatLastSet: () -> Void
    var onWarmup: () -> Void = {}
    var onOpenSuperset: () -> Void = {}
    var onOpenRest: () -> Void = {}
    var onExerciseOptions: () -> Void = {}

    private var presentation: ActiveWorkoutExerciseMenuPresentation {
        ActiveWorkoutExerciseMenuPresentation.make(
            exerciseName: exerciseName,
            isCompleted: false
        )
    }

    var body: some View {
        Menu {
            Button(presentation.title(for: .swap), systemImage: "arrow.left.arrow.right", action: onSwap)
                .accessibilityLabel("Swap \(exerciseName) for this session")
                .accessibilityHint("Replaces this exercise for today without changing your plan")
            Button(presentation.title(for: .skip), systemImage: "forward.end", action: onSkip)
                .accessibilityLabel("Skip \(exerciseName)")
                .accessibilityHint("Marks this exercise skipped and opens the next one")
            Button(presentation.title(for: .repeatLast), systemImage: "arrow.counterclockwise", action: onRepeatLastSet)
                .disabled(!canRepeatLastSet)
                .accessibilityLabel("Repeat last set of \(exerciseName)")
                .accessibilityHint(
                    canRepeatLastSet
                        ? "Logs another set with the same weight and reps"
                        : "Log a set first to repeat it"
                )
            if showsWarmupButton {
                Button(presentation.title(for: .warmup), systemImage: "flame", action: onWarmup)
                    .disabled(!warmupEnabled)
                    .accessibilityLabel("Warm-up sets for \(exerciseName)")
                    .accessibilityHint(
                        warmupEnabled
                            ? "Opens a warm-up ramp from the working weight"
                            : warmupDisabledHint
                    )
            }
            if showsSupersetButton {
                Button(
                    isPairedInSuperset ? "Linked" : presentation.title(for: .superset),
                    systemImage: "link",
                    action: onOpenSuperset
                )
                .accessibilityLabel(
                    isPairedInSuperset
                        ? "Edit superset for \(exerciseName)"
                        : "Pair \(exerciseName) as a superset"
                )
                .accessibilityHint("Lists remaining exercises in today's workout")
            }
            Button(presentation.title(for: .rest), systemImage: "timer", action: onOpenRest)
                .accessibilityLabel("Rest for \(exerciseName)")
                .accessibilityHint("Opens notes and rest for this exercise")
            Button(presentation.title(for: .exerciseOptions), systemImage: "slider.horizontal.3", action: onExerciseOptions)
                .accessibilityLabel("Exercise options for \(exerciseName)")
                .accessibilityHint("Opens unilateral, plan slot, notes, and other exercise setup")
        } label: {
            Image(systemName: "ellipsis")
                .carbideRowTitle()
                .foregroundStyle(FitlogPalette.primaryText)
                .carbideTapTarget()
        }
        .accessibilityLabel(presentation.overflowAccessibilityLabel)
        .accessibilityHint("Opens swap, skip, repeat, warm-up, superset, rest, and exercise options")
        .accessibilityIdentifier(FitLogA11yID.activeWorkoutExerciseOverflow)
    }
}

#Preview("Template slot row") {
    WorkoutExerciseActionsBar(
        exerciseName: "T-Bar Row",
        canRepeatLastSet: true,
        showsWarmupButton: true,
        onSwap: {},
        onSkip: {},
        onRepeatLastSet: {}
    )
    .padding()
}

#Preview("Mid-round, no sets yet — dark") {
    WorkoutExerciseActionsBar(
        exerciseName: "Lat Pulldown",
        canRepeatLastSet: false,
        showsWarmupButton: true,
        warmupEnabled: false,
        isPairedInSuperset: true,
        onSwap: {},
        onSkip: {},
        onRepeatLastSet: {}
    )
    .padding()
    .preferredColorScheme(.dark)
}

//
//  WorkoutExerciseActionsBar.swift
//  FitLog
//
//  Focused-exercise overflow beside the exercise title. Swap, Skip, Repeat
//  last, Warm-up, Superset, Rest, and Done live in this single menu.
//

import SwiftUI

struct WorkoutExerciseActionsBar: View {
    let exerciseName: String
    let canRepeatLastSet: Bool
    let supersetToggleTitle: String
    let showsEndSupersetRound: Bool
    /// Present only for template slots, where the plan itself can be changed.
    let canChangePlanSlot: Bool
    var showsWarmupButton: Bool = false
    var warmupEnabled: Bool = true
    var warmupDisabledHint: String = "Warm-up sets need a loaded working weight"
    var showsSupersetButton: Bool = true
    var isPairedInSuperset: Bool = false
    var isUnilateral: Bool = false
    var isCompleted: Bool = false
    var onToggleUnilateral: (() -> Void)? = nil
    let onSwap: () -> Void
    let onSkip: () -> Void
    let onRepeatLastSet: () -> Void
    var onWarmup: () -> Void = {}
    var onOpenSuperset: () -> Void = {}
    var onOpenRest: () -> Void = {}
    let onFocusExercise: () -> Void
    let onToggleSuperset: () -> Void
    let onEndSupersetRound: () -> Void
    let onMarkCompleted: () -> Void
    var onUndoCompleted: () -> Void = {}
    let onChangePlanSlot: () -> Void
    let onRemove: () -> Void
    var bodyweightMode: Bool = false
    var onToggleBodyweight: (() -> Void)? = nil
    var onPlates: (() -> Void)? = nil
    var onNotes: (() -> Void)? = nil
    var onFullLog: (() -> Void)? = nil

    private var presentation: ActiveWorkoutExerciseMenuPresentation {
        ActiveWorkoutExerciseMenuPresentation.make(
            exerciseName: exerciseName,
            isCompleted: isCompleted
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
            Button(
                presentation.title(for: .completion),
                systemImage: isCompleted ? "arrow.uturn.backward.circle" : "checkmark.circle",
                action: isCompleted ? onUndoCompleted : onMarkCompleted
            )
            .accessibilityHint(
                isCompleted
                    ? "Marks this exercise as not completed"
                    : "Finishes this exercise and opens the next one"
            )

            if onToggleBodyweight != nil || onPlates != nil || onNotes != nil || onFullLog != nil {
                Divider()
                if let onToggleBodyweight {
                    Button(
                        bodyweightMode ? "Bodyweight on" : presentation.title(for: .bodyweight),
                        systemImage: "figure.strengthtraining.traditional",
                        action: onToggleBodyweight
                    )
                    .accessibilityLabel(bodyweightMode ? "Bodyweight mode on" : "Bodyweight mode off")
                    .accessibilityHint("Toggles bodyweight logging with added or assisted load")
                }
                if let onPlates {
                    Button(presentation.title(for: .plates), systemImage: "scalemass", action: onPlates)
                        .accessibilityLabel("Plate calculator")
                        .accessibilityHint("Opens the plate calculator for this set")
                }
                if let onNotes {
                    Button(presentation.title(for: .notes), systemImage: "note.text", action: onNotes)
                        .accessibilityLabel("Exercise notes")
                        .accessibilityHint("Expands notes and configuration for this exercise")
                }
                if let onFullLog {
                    Button(presentation.title(for: .fullLog), systemImage: "slider.horizontal.3", action: onFullLog)
                        .accessibilityLabel("Full set log")
                        .accessibilityHint("Opens RPE, drop sets, timed sets, and advanced options")
                }
            }

            Divider()

            Button("Focus this exercise", systemImage: "scope", action: onFocusExercise)
            if let onToggleUnilateral {
                Button(
                    isUnilateral ? "Log both sides together" : "Log left and right separately",
                    systemImage: isUnilateral ? "rectangle.split.2x1" : "figure.strengthtraining.functional",
                    action: onToggleUnilateral
                )
            }
            Button(supersetToggleTitle, systemImage: "bolt.horizontal", action: onToggleSuperset)
            if showsEndSupersetRound {
                Button("End superset round", systemImage: "bolt.horizontal.circle", action: onEndSupersetRound)
            }
            if canChangePlanSlot {
                Button("Change the plan slot", systemImage: "calendar.badge.clock", action: onChangePlanSlot)
            }
            Button("Remove from workout", systemImage: "trash", role: .destructive, action: onRemove)
        } label: {
            Image(systemName: "ellipsis")
                .carbideRowTitle()
                .foregroundStyle(FitlogPalette.primaryText)
                .carbideTapTarget()
        }
        .accessibilityLabel(presentation.overflowAccessibilityLabel)
            .accessibilityHint("Opens swap, skip, repeat, warm-up, superset, rest, logging tools, and completion")
        .accessibilityIdentifier(FitLogA11yID.activeWorkoutExerciseOverflow)
    }
}

#Preview("Template slot row") {
    WorkoutExerciseActionsBar(
        exerciseName: "T-Bar Row",
        canRepeatLastSet: true,
        supersetToggleTitle: "Add to superset round",
        showsEndSupersetRound: false,
        canChangePlanSlot: true,
        showsWarmupButton: true,
        onSwap: {},
        onSkip: {},
        onRepeatLastSet: {},
        onFocusExercise: {},
        onToggleSuperset: {},
        onEndSupersetRound: {},
        onMarkCompleted: {},
        onChangePlanSlot: {},
        onRemove: {}
    )
    .padding()
}

#Preview("Mid-round, no sets yet — dark") {
    WorkoutExerciseActionsBar(
        exerciseName: "Lat Pulldown",
        canRepeatLastSet: false,
        supersetToggleTitle: "Remove from superset round",
        showsEndSupersetRound: true,
        canChangePlanSlot: false,
        showsWarmupButton: true,
        warmupEnabled: false,
        isPairedInSuperset: true,
        onSwap: {},
        onSkip: {},
        onRepeatLastSet: {},
        onFocusExercise: {},
        onToggleSuperset: {},
        onEndSupersetRound: {},
        onMarkCompleted: {},
        onChangePlanSlot: {},
        onRemove: {}
    )
    .padding()
    .preferredColorScheme(.dark)
}

//
//  WorkoutExerciseActionsBar.swift
//  FitLog
//
//  Always-visible actions for the focused exercise in the active workout sheet.
//

import SwiftUI

/// Swap is the most common mid-workout action, so it sits in the header with everything
/// rarer behind overflow, instead of being buried in a collapsed group.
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
    var onToggleUnilateral: (() -> Void)? = nil
    let onSwap: () -> Void
    let onSkip: () -> Void
    let onRepeatLastSet: () -> Void
    var onWarmup: () -> Void = {}
    var onOpenSuperset: () -> Void = {}
    let onFocusExercise: () -> Void
    let onToggleSuperset: () -> Void
    let onEndSupersetRound: () -> Void
    let onMarkCompleted: () -> Void
    let onChangePlanSlot: () -> Void
    let onRemove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            HStack(spacing: CarbideSpacing.xs) {
                Button(action: onSwap) {
                    Label("Swap", systemImage: "arrow.left.arrow.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FitlogPalette.accent)
                        .padding(.horizontal, CarbideSpacing.xxs)
                        .frame(minHeight: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Swap \(exerciseName) for this session")
                .accessibilityHint("Replaces this exercise for today without changing your plan")

                Button(action: onSkip) {
                    Label("Skip", systemImage: "forward.end")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .padding(.horizontal, CarbideSpacing.xxs)
                        .frame(minHeight: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Skip \(exerciseName)")
                .accessibilityHint("Marks this exercise skipped and opens the next one")

                Button(action: onRepeatLastSet) {
                    Label("Repeat last", systemImage: "arrow.counterclockwise")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .padding(.horizontal, CarbideSpacing.xxs)
                        .frame(minHeight: 36)
                }
                .buttonStyle(.plain)
                .disabled(!canRepeatLastSet)
                .opacity(canRepeatLastSet ? 1 : 0.5)
                .accessibilityLabel("Repeat last set of \(exerciseName)")
                .accessibilityHint(
                    canRepeatLastSet
                        ? "Logs another set with the same weight and reps"
                        : "Log a set first to repeat it"
                )

                Spacer(minLength: CarbideSpacing.xxs)

                Menu {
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
                    Divider()
                    Button("Mark completed", systemImage: "checkmark.circle", action: onMarkCompleted)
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
                .accessibilityLabel("More actions for \(exerciseName)")
            }

            if showsWarmupButton || showsSupersetButton {
                HStack(spacing: CarbideSpacing.xs) {
                    if showsWarmupButton {
                        Button(action: onWarmup) {
                            Label("Warm-up", systemImage: "flame")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(warmupEnabled ? FitlogPalette.caution : FitlogPalette.secondaryText)
                                .padding(.horizontal, CarbideSpacing.xxs)
                                .carbideTapTarget()
                        }
                        .buttonStyle(.plain)
                        .disabled(!warmupEnabled)
                        .opacity(warmupEnabled ? 1 : 0.5)
                        .accessibilityLabel("Warm-up sets for \(exerciseName)")
                        .accessibilityHint(
                            warmupEnabled
                                ? "Opens a warm-up ramp from the working weight"
                                : warmupDisabledHint
                        )
                    }
                    if showsSupersetButton {
                        Button(action: onOpenSuperset) {
                            Label(isPairedInSuperset ? "Linked" : "Superset", systemImage: "link")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(FitlogPalette.accent)
                                .padding(.horizontal, CarbideSpacing.xxs)
                                .carbideTapTarget()
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(
                            isPairedInSuperset
                                ? "Edit superset for \(exerciseName)"
                                : "Pair \(exerciseName) as a superset"
                        )
                        .accessibilityHint("Lists remaining exercises in today's workout")
                    }
                    Spacer(minLength: 0)
                }
            }
        }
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

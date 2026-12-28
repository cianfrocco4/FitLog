//
//  ActiveWorkoutMergedHeader.swift
//  FitLog
//
//  One compact Active Workout header: title, elapsed timer, optional rest
//  pill, a single overflow menu, and a single Finish control.
//

import SwiftUI

struct ActiveWorkoutMergedHeader: View {
    let presentation: ActiveWorkoutHeaderPresentation
    var elapsedSnapshot: ActiveWorkoutElapsedTimerSnapshot? = nil
    var restSnapshot: ActiveWorkoutRestTimerSnapshot? = nil
    let onPauseResume: () -> Void
    let onWorkoutNotes: () -> Void
    let onReorder: () -> Void
    let onDiscard: () -> Void
    let onFinish: () -> Void
    var onAdjustRest: ((Int) -> Void)? = nil
    var onSkipRest: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .center, spacing: CarbideSpacing.xs) {
            VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
                Text(presentation.title)
                    .carbideRowTitle()
                    .foregroundStyle(FitlogPalette.primaryText)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)

                HStack(spacing: CarbideSpacing.xs) {
                    if let elapsedSnapshot {
                        IsolatedElapsedTimerText(snapshot: elapsedSnapshot)
                    } else {
                        Text(presentation.elapsedFormatted)
                            .carbideTabularNumericPill()
                            .foregroundStyle(FitlogPalette.primaryText)
                            .accessibilityLabel("Elapsed \(presentation.elapsedFormatted)")
                    }

                    if let restSnapshot, restSnapshot.isActive {
                        IsolatedRestTimerPill(snapshot: restSnapshot)
                    } else if let restPillText = presentation.restPillText {
                        Text(restPillText)
                            .carbideCaption()
                            .foregroundStyle(FitlogPalette.primaryText)
                            .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
                            .padding(.vertical, CarbideSpacing.xxs)
                            .background(FitlogPalette.ice.opacity(0.18), in: Capsule())
                            .accessibilityLabel("Rest timer")
                            .accessibilityValue(restPillText)
                    }
                }

                if presentation.showsRestSkipControls {
                    HStack(spacing: CarbideSpacing.xs) {
                        if let onAdjustRest {
                            Button {
                                onAdjustRest(-15)
                            } label: {
                                Text("−15")
                                    .carbideCaption()
                                    .fontWeight(.semibold)
                                    .foregroundStyle(FitlogPalette.primaryText)
                                    .carbideTapTarget()
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Subtract 15 seconds from rest")

                            Button {
                                onAdjustRest(15)
                            } label: {
                                Text("+15")
                                    .carbideCaption()
                                    .fontWeight(.semibold)
                                    .foregroundStyle(FitlogPalette.primaryText)
                                    .carbideTapTarget()
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Add 15 seconds to rest")
                        }
                        if let onSkipRest {
                            Button(action: onSkipRest) {
                                Text("Skip")
                                    .carbideCaption()
                                    .fontWeight(.semibold)
                                    .foregroundStyle(FitlogPalette.primaryText)
                                    .carbideTapTarget()
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Skip rest")
                            .accessibilityHint("Ends the rest timer immediately")
                            .accessibilityIdentifier(FitLogA11yID.activeWorkoutSkipRest)
                        }
                    }
                }
            }

            Spacer(minLength: CarbideSpacing.xs)

            Menu {
                Button(presentation.overflowTitle(for: .pauseResume), action: onPauseResume)
                Button(presentation.overflowTitle(for: .workoutNotes), action: onWorkoutNotes)
                Button(presentation.overflowTitle(for: .reorder), action: onReorder)
                Button(presentation.overflowTitle(for: .discard), role: .destructive, action: onDiscard)
            } label: {
                Image(systemName: "ellipsis")
                    .carbideRowTitle()
                    .foregroundStyle(FitlogPalette.primaryText)
                    .carbideTapTarget()
            }
            .accessibilityLabel(presentation.overflowAccessibilityLabel)
            .accessibilityHint("Opens pause, notes, reorder, and discard")
            .accessibilityIdentifier(FitLogA11yID.activeWorkoutOverflow)

            Button(action: onFinish) {
                Text(presentation.finishTitle)
                    .carbideRowTitle()
                    .foregroundStyle(FitlogPalette.primaryText)
                    .carbideTapTarget()
            }
            .buttonStyle(.plain)
            .carbideToolbarTextButton()
            .accessibilityLabel(presentation.finishAccessibilityLabel)
            .accessibilityHint("Starts finish checks; saves to history if you confirm")
            .accessibilityIdentifier(FitLogA11yID.activeWorkoutFinish)
        }
        .padding(.horizontal, CarbideSpacing.screenHorizontalMargin)
        .padding(.vertical, CarbideSpacing.xs)
        .background(FitlogPalette.canvas)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(FitlogPalette.cardBorder)
                .frame(height: CarbideSpacing.hairlineDividerHeight)
        }
        // Keep Finish, overflow, and Skip rest as separate controls. An identifier
        // on this stack otherwise collapses the header into one Button, so a
        // Skip rest tap lands on the header and the 1 Hz countdown never stops.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(FitLogA11yID.activeWorkoutHeader)
    }
}

#Preview("Idle header") {
    ActiveWorkoutMergedHeader(
        presentation: .make(
            workoutTitle: "Upper A",
            elapsedFormatted: "12:34",
            remainingRestSeconds: 0,
            isPaused: false,
            isSheetExpanded: true
        ),
        onPauseResume: {},
        onWorkoutNotes: {},
        onReorder: {},
        onDiscard: {},
        onFinish: {}
    )
}

#Preview("Resting header dark") {
    ActiveWorkoutMergedHeader(
        presentation: .make(
            workoutTitle: "Upper A",
            elapsedFormatted: "18:02",
            remainingRestSeconds: 45,
            isPaused: false,
            isSheetExpanded: true
        ),
        onPauseResume: {},
        onWorkoutNotes: {},
        onReorder: {},
        onDiscard: {},
        onFinish: {}
    )
    .preferredColorScheme(.dark)
}

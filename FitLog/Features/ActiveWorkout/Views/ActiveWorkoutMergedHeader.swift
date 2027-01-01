//
//  ActiveWorkoutMergedHeader.swift
//  FitLog
//
//  One compact Active Workout header: title, elapsed timer, a single
//  overflow menu, and a single Finish control. Active rest lives on one
//  unified bar directly below that header row.
//

import SwiftUI

struct ActiveWorkoutMergedHeader: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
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
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            headerRow

            if showsActiveRestBar {
                activeRestBar
                FirstRunInlineTipView(tip: FirstRunRestBarTip(), tipID: .restBar)
            } else {
                FirstRunInlineTipView(tip: FirstRunFinishWorkoutTip(), tipID: .finishWorkout)
            }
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

    private var headerRow: some View {
        HStack(alignment: .center, spacing: CarbideSpacing.sm) {
            VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
                Text(presentation.title)
                    .carbideRowTitle()
                    .foregroundStyle(FitlogPalette.primaryText)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)

                elapsedTimerLabel
            }

            Spacer(minLength: CarbideSpacing.sm)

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
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .carbideTapTarget()
            }
            .buttonStyle(.plain)
            .carbideToolbarTextButton()
            .accessibilityLabel(presentation.finishAccessibilityLabel)
            .accessibilityHint("Starts finish checks; saves to history if you confirm")
            .accessibilityIdentifier(FitLogA11yID.activeWorkoutFinish)
        }
    }

    @ViewBuilder
    private var elapsedTimerLabel: some View {
        if let elapsedSnapshot {
            IsolatedElapsedTimerText(snapshot: elapsedSnapshot)
        } else {
            Text(presentation.elapsedFormatted)
                .carbideTabularNumericPill()
                .foregroundStyle(FitlogPalette.primaryText)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .monospacedDigit()
                .minimumScaleFactor(0.85)
                .accessibilityLabel("Elapsed \(presentation.elapsedFormatted)")
        }
    }

    private var showsActiveRestBar: Bool {
        if let restSnapshot {
            return restSnapshot.isActive
        }
        return presentation.showsRestSkipControls || presentation.restPillText != nil
    }

    private var activeRestBar: some View {
        HStack(alignment: .center, spacing: CarbideSpacing.xs) {
            if let restSnapshot, restSnapshot.isActive {
                IsolatedRestTimerPill(snapshot: restSnapshot)
            } else if let restPillText = presentation.restPillText {
                Text(restPillText)
                    .carbideTabularNumericPill()
                    .foregroundStyle(FitlogPalette.primaryText)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .monospacedDigit()
                    .minimumScaleFactor(0.85)
                    .accessibilityLabel("Rest timer")
                    .accessibilityValue(restPillText)
            }

            Spacer(minLength: CarbideSpacing.sm)

            if presentation.showsRestSkipControls {
                HStack(spacing: dynamicTypeSize.isAccessibilitySize ? CarbideSpacing.sm : CarbideSpacing.xs) {
                    if let onAdjustRest {
                        restControlButton(
                            title: "−15",
                            accessibilityLabel: "Subtract 15 seconds from rest"
                        ) {
                            onAdjustRest(-15)
                        }

                        restControlButton(
                            title: "+15",
                            accessibilityLabel: "Add 15 seconds to rest"
                        ) {
                            onAdjustRest(15)
                        }
                    }
                    if let onSkipRest {
                        Button(action: onSkipRest) {
                            restControlLabel("Skip")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Skip rest")
                        .accessibilityHint("Ends the rest timer immediately")
                        .accessibilityIdentifier(FitLogA11yID.activeWorkoutSkipRest)
                    }
                }
            }
        }
        .padding(.horizontal, CarbideSpacing.sm)
        .padding(.vertical, CarbideSpacing.xs)
        .carbideCardChrome(cornerRadius: CarbideRadius.cardCompact)
    }

    private func restControlButton(
        title: String,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            restControlLabel(title)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }

    private func restControlLabel(_ title: String) -> some View {
        Text(title)
            .carbideCaption()
            .fontWeight(.semibold)
            .foregroundStyle(FitlogPalette.primaryText)
            .lineLimit(1)
            .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 0.75 : 1)
            .fixedSize(horizontal: true, vertical: false)
            .carbideTapTarget()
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

#Preview("Hour elapsed header") {
    ActiveWorkoutMergedHeader(
        presentation: .make(
            workoutTitle: "Upper A",
            elapsedFormatted: "7:13:53",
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
            elapsedFormatted: "7:13:53",
            remainingRestSeconds: 70,
            isPaused: false,
            isSheetExpanded: true
        ),
        onPauseResume: {},
        onWorkoutNotes: {},
        onReorder: {},
        onDiscard: {},
        onFinish: {},
        onAdjustRest: { _ in },
        onSkipRest: {}
    )
    .preferredColorScheme(.dark)
}

#Preview("Resting header light") {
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
        onFinish: {},
        onAdjustRest: { _ in },
        onSkipRest: {}
    )
    .preferredColorScheme(.light)
}

//
//  IsolatedInlineTimeSetTimerButton.swift
//  FitLog
//
//  Compact tap-to-start hold timer for Timed sets. TimelineView ticks stay
//  inside this leaf so the Active Workout sheet never re-renders every second.
//

import SwiftUI

struct IsolatedInlineTimeSetTimerButton: View {
    let snapshot: InlineTimeSetTimerSnapshot
    let onToggle: () -> Void
    let onEditSeconds: () -> Void

    /// Long-press editing and the button action can both succeed; skip the
    /// release toggle so manual seconds stay open.
    @State private var ignoreToggleAfterLongPress = false

    var body: some View {
        Button(action: handleToggle) {
            Group {
                if snapshot.isRunning {
                    TimelineView(
                        .periodic(
                            from: snapshot.timelineAnchor,
                            by: ActiveWorkoutTimerIsolation.tickInterval
                        )
                    ) { context in
                        timerLabel(
                            formatted: snapshot.formattedElapsed(at: context.date),
                            isRunning: true
                        )
                    }
                } else {
                    timerLabel(
                        formatted: snapshot.formattedElapsed(at: Date()),
                        isRunning: false
                    )
                }
            }
            .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
            .padding(.vertical, CarbideSpacing.pillVerticalPadding)
            .background(FitlogPalette.subtleFill)
            .clipShape(RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous))
            .carbideTapTarget()
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                beginEditingFromLongPress()
            }
        )
        .accessibilityLabel(accessibilityLabelText)
        .accessibilityHint("Tap to start or pause. Long press to edit seconds.")
        .accessibilityIdentifier(FitLogA11yID.inlineTimeSetTimer)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Edit seconds", onEditSeconds)
    }

    private func handleToggle() {
        if ignoreToggleAfterLongPress {
            ignoreToggleAfterLongPress = false
            return
        }
        onToggle()
    }

    private func beginEditingFromLongPress() {
        ignoreToggleAfterLongPress = true
        onEditSeconds()
    }

    private var accessibilityLabelText: String {
        let formatted = snapshot.formattedElapsed(at: Date())
        if snapshot.isRunning {
            return "Hold timer running, \(formatted)"
        }
        if snapshot.elapsedSeconds(at: Date()) > 0 {
            return "Hold timer paused, \(formatted)"
        }
        return "Hold timer, \(formatted)"
    }

    private func timerLabel(formatted: String, isRunning: Bool) -> some View {
        HStack(spacing: CarbideSpacing.xxs) {
            Text(formatted)
                .carbideTabularNumericPill()
                .foregroundStyle(FitlogPalette.primaryText)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .monospacedDigit()
            Image(systemName: isRunning ? "pause.fill" : "play.fill")
                .carbideCaption()
                .foregroundStyle(FitlogPalette.accent)
                .accessibilityHidden(true)
        }
    }
}

#Preview("Idle") {
    IsolatedInlineTimeSetTimerButton(
        snapshot: InlineTimeSetTimerSnapshot(accumulatedSeconds: 0, runningSince: nil),
        onToggle: {},
        onEditSeconds: {}
    )
    .padding()
    .background(FitlogPalette.canvas)
}

#Preview("Paused dark") {
    IsolatedInlineTimeSetTimerButton(
        snapshot: InlineTimeSetTimerSnapshot(accumulatedSeconds: 42, runningSince: nil),
        onToggle: {},
        onEditSeconds: {}
    )
    .padding()
    .background(FitlogPalette.canvas)
    .preferredColorScheme(.dark)
}

#Preview("Hour hold light") {
    IsolatedInlineTimeSetTimerButton(
        snapshot: InlineTimeSetTimerSnapshot(accumulatedSeconds: 3_725, runningSince: nil),
        onToggle: {},
        onEditSeconds: {}
    )
    .padding()
    .background(FitlogPalette.canvas)
    .preferredColorScheme(.light)
}

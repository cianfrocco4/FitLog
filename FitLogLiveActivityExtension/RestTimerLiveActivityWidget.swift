//
//  RestTimerLiveActivityWidget.swift
//  FitLogLiveActivityExtension
//

import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

struct RestTimerLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestTimerActivityAttributes.self) { context in
            RestTimerLockScreenBanner(context: context)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.exerciseName)
                            .font(.headline.weight(.semibold))
                            .lineLimit(1)
                        Text(context.state.setProgressLabel)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .accessibilityElement(children: .combine)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    RestTimerCountdownLabel(
                        state: context.state,
                        font: .title2.weight(.bold).monospacedDigit()
                    )
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(nextSetCopy(for: context.state))
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                        if !context.state.shouldShowCompleted() {
                            RestTimerLiveActivityActionRow()
                        }
                    }
                }
            } compactLeading: {
                Image(systemName: "dumbbell.fill")
                    .foregroundStyle(.tint)
                    .accessibilityLabel("Rest timer")
            } compactTrailing: {
                RestTimerCountdownLabel(
                    state: context.state,
                    font: .caption2.weight(.bold).monospacedDigit()
                )
                .frame(minWidth: 36, maxWidth: 52)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            } minimal: {
                RestTimerMinimalProgress(state: context.state)
            }
        }
    }
}

private struct RestTimerLockScreenBanner: View {
    let context: ActivityViewContext<RestTimerActivityAttributes>

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(context.state.exerciseName)
                    .font(.headline.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(context.state.setProgressLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            HStack(alignment: .center, spacing: 12) {
                Text(nextSetCopy(for: context.state))
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Spacer(minLength: 8)
                RestTimerCountdownLabel(
                    state: context.state,
                    font: .system(size: 32, weight: .bold, design: .rounded).monospacedDigit()
                )
            }

            RestTimerProgressBar(state: context.state)

            if !context.state.shouldShowCompleted() {
                RestTimerLiveActivityActionRow()
            }
        }
        .padding()
        .accessibilityElement(children: .contain)
    }
}

private struct RestTimerCountdownLabel: View {
    let state: RestTimerActivityAttributes.ContentState
    let font: Font

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            if state.shouldShowCompleted(at: timeline.date) {
                Text("GO")
                    .font(font)
                    .foregroundStyle(.green)
                    .accessibilityLabel("Rest complete")
            } else if let interval = state.safeTimerInterval {
                Text(timerInterval: interval, countsDown: true)
                    .font(font)
                    .monospacedDigit()
                    .accessibilityLabel("Rest remaining")
            } else {
                Text("0:00")
                    .font(font)
                    .monospacedDigit()
                    .accessibilityLabel("Rest remaining")
            }
        }
    }
}

private struct RestTimerProgressBar: View {
    let state: RestTimerActivityAttributes.ContentState

    var body: some View {
        Group {
            if let interval = state.safeTimerInterval {
                ProgressView(timerInterval: interval, countsDown: true)
                    .progressViewStyle(.linear)
            } else {
                ProgressView(value: state.shouldShowCompleted() ? 0 : 1)
                    .progressViewStyle(.linear)
            }
        }
        .tint(state.shouldShowCompleted() ? .green : .accentColor)
        .clipShape(Capsule())
        .accessibilityLabel("Rest progress")
    }
}

private struct RestTimerMinimalProgress: View {
    let state: RestTimerActivityAttributes.ContentState

    var body: some View {
        if let interval = state.safeTimerInterval {
            ProgressView(timerInterval: interval, countsDown: true)
                .progressViewStyle(.circular)
                .tint(.accentColor)
                .accessibilityLabel("Rest timer")
        } else {
            Image(systemName: state.shouldShowCompleted() ? "checkmark.circle.fill" : "timer")
                .foregroundStyle(state.shouldShowCompleted() ? Color.green : Color.accentColor)
                .accessibilityLabel(state.shouldShowCompleted() ? "Rest complete" : "Rest timer")
        }
    }
}

private struct RestTimerLiveActivityActionRow: View {
    var body: some View {
        HStack(spacing: 8) {
            Button(intent: AddRestTimeLiveActivityIntent()) {
                Text("+15s")
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 28)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Add 15 seconds")
            .accessibilityHint("Extends the rest timer by 15 seconds")
            .accessibilityAddTraits(.isButton)

            Button(intent: SkipRestTimerLiveActivityIntent()) {
                Text("Skip")
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 28)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Skip rest")
            .accessibilityHint("Ends the rest timer immediately")
            .accessibilityAddTraits(.isButton)

            Button(intent: CompleteRestTimerLiveActivityIntent()) {
                Text("Done")
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 28)
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)
            .accessibilityLabel("Done")
            .accessibilityHint("Finishes rest so you can log the next set")
            .accessibilityAddTraits(.isButton)
        }
    }
}

private func nextSetCopy(for state: RestTimerActivityAttributes.ContentState) -> String {
    if let target = state.nextSetTarget, !target.isEmpty {
        return "Next: \(target)"
    }
    return "Ready for next set"
}

@main
struct FitLogLiveActivityExtensionBundle: WidgetBundle {
    var body: some Widget {
        RestTimerLiveActivityWidget()
    }
}

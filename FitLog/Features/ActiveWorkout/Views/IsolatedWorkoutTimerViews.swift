//
//  IsolatedWorkoutTimerViews.swift
//  FitLog
//
//  1-second elapsed and rest labels. TimelineView ticks stay inside these
//  leaves so the Active Workout sheet, menus, and text fields stay still.
//

import SwiftUI

struct IsolatedElapsedTimerText: View {
    let snapshot: ActiveWorkoutElapsedTimerSnapshot

    var body: some View {
        TimelineView(.periodic(from: .now, by: ActiveWorkoutTimerIsolation.tickInterval)) { context in
            let formatted = snapshot.formattedElapsed(at: context.date)
            Text(formatted)
                .carbideTabularNumericPill()
                .foregroundStyle(FitlogPalette.primaryText)
                .accessibilityLabel("Elapsed \(formatted)")
        }
    }
}

struct IsolatedRestTimerPill: View {
    let snapshot: ActiveWorkoutRestTimerSnapshot

    var body: some View {
        TimelineView(.periodic(from: .now, by: ActiveWorkoutTimerIsolation.tickInterval)) { context in
            if let restPillText = ActiveWorkoutTimerIsolation.restPillText(
                remainingSeconds: snapshot.remainingSeconds(at: context.date)
            ) {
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
    }
}

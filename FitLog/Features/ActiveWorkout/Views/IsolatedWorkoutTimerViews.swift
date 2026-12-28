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
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .monospacedDigit()
                .minimumScaleFactor(0.85)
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
                    .carbideTabularNumericPill()
                    .foregroundStyle(FitlogPalette.primaryText)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .monospacedDigit()
                    .minimumScaleFactor(0.85)
                    .accessibilityLabel("Rest timer")
                    .accessibilityValue(restPillText)
            }
        }
    }
}

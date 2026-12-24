//
//  ProgressionTargetCueView.swift
//  FitLog
//
//  Single-line, secondary-text progression cue under the exercise title.
//

import SwiftUI

struct ProgressionTargetCueView: View {
    let cue: ProgressionTargetCue

    var body: some View {
        Text(cue.line)
            .font(.caption2)
            .foregroundStyle(cue.isLimited ? FitlogPalette.caution : FitlogPalette.secondaryText)
            .lineLimit(2)
            .minimumScaleFactor(0.85)
            .accessibilityLabel(cue.accessibilityLabel)
            .accessibilityIdentifier(FitLogA11yID.inlineTargetCue)
            .accessibilityAddTraits(.isStaticText)
    }
}

#Preview("Normal") {
    ProgressionTargetCueView(
        cue: ProgressionTargetCue(
            line: "Target: 3×8 @ 135 lb",
            accessibilityLabel: "Target: 3 by 8 at 135 lb",
            isPaused: false,
            isLimited: false
        )
    )
    .padding()
}

#Preview("Paused dark") {
    ProgressionTargetCueView(
        cue: ProgressionTargetCue(
            line: "Paused · Target: 3×8 @ 135 lb",
            accessibilityLabel: "Paused. Target: 3 by 8 at 135 lb",
            isPaused: true,
            isLimited: false
        )
    )
    .padding()
    .background(FitlogPalette.canvas)
    .preferredColorScheme(.dark)
}

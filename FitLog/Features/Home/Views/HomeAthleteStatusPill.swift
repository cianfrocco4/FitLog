//
//  HomeAthleteStatusPill.swift
//  FitLog
//
//  Compact 1-tap athlete status for active limitations or Consistency Lock.
//  Opens the unified Athlete Status half-sheet shared with More.
//

import SwiftUI

struct HomeAthleteStatusPill: View {
    let presentation: AthleteStatusPresentation
    var action: () -> Void

    var body: some View {
        if presentation.isVisible {
            Button(action: action) {
                Text(presentation.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FitlogPalette.accent)
                    .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
                    .padding(.vertical, CarbideSpacing.pillVerticalPadding)
                    .carbideTapTarget()
                    .overlay {
                        Capsule()
                            .strokeBorder(FitlogPalette.hairline, lineWidth: 1)
                    }
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(presentation.accessibilityLabel)
            .accessibilityHint(presentation.accessibilityHint)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(FitLogA11yID.homeAthleteStatusPill)
        }
    }
}

#if DEBUG
#Preview("Athlete status lock") {
    HomeAthleteStatusPill(
        presentation: AthleteStatusPresentation.make(
            activeLimitationCount: 0,
            lockReason: .travel
        ),
        action: {}
    )
    .padding()
    .background(FitlogPalette.canvas)
}

#Preview("Athlete status limitations dark") {
    HomeAthleteStatusPill(
        presentation: AthleteStatusPresentation.make(
            activeLimitationCount: 2,
            lockReason: nil
        ),
        action: {}
    )
    .padding()
    .background(FitlogPalette.canvas)
    .preferredColorScheme(.dark)
}
#endif

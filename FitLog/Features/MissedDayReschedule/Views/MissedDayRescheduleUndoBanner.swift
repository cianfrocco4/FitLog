//
//  MissedDayRescheduleUndoBanner.swift
//  FitLog
//
//  Compact one-tap undo row shown immediately after applying a reschedule.
//

import SwiftUI

struct MissedDayRescheduleUndoBanner: View {
    let presentation: MissedDayRescheduleUndoPresentation
    var onUndo: () -> Void

    var body: some View {
        if presentation.isVisible {
            VStack(alignment: .leading, spacing: 0) {
                hairline
                HStack(alignment: .center, spacing: 12) {
                    Text(presentation.message)
                        .font(.subheadline)
                        .foregroundStyle(FitlogPalette.primaryText)
                    Spacer(minLength: 8)
                    Button(presentation.undoTitle, action: onUndo)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FitlogPalette.accent)
                        .accessibilityLabel(presentation.undoTitle)
                        .accessibilityHint(presentation.accessibilityHint)
                        .accessibilityAddTraits(.isButton)
                }
                .padding(.vertical, 10)
                hairline
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(presentation.accessibilityLabel)
        }
    }

    private var hairline: some View {
        Rectangle()
            .fill(FitlogPalette.cardBorder)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

#Preview("Undo banner") {
    MissedDayRescheduleUndoBanner(
        presentation: MissedDayReschedulePresentation.undoBanner(hasUndoToken: true),
        onUndo: {}
    )
    .padding(.horizontal, 16)
    .background(FitlogPalette.canvas)
}

#Preview("Undo banner Dark") {
    MissedDayRescheduleUndoBanner(
        presentation: MissedDayReschedulePresentation.undoBanner(hasUndoToken: true),
        onUndo: {}
    )
    .padding(.horizontal, 16)
    .background(FitlogPalette.canvas)
    .preferredColorScheme(.dark)
}

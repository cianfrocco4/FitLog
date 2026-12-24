//
//  PlanDragRescheduleUndoBanner.swift
//  FitLog
//

import SwiftUI

struct PlanDragRescheduleUndoBanner: View {
    let presentation: PlanDragRescheduleUndoPresentation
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
                        .frame(minHeight: 44)
                        .accessibilityLabel(presentation.undoTitle)
                        .accessibilityHint(presentation.accessibilityHint)
                        .accessibilityAddTraits(.isButton)
                }
                .padding(.vertical, 4)
                hairline
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(presentation.accessibilityLabel)
            .accessibilityIdentifier(FitLogA11yID.planRescheduleUndo)
        }
    }

    private var hairline: some View {
        Rectangle()
            .fill(FitlogPalette.cardBorder)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

#Preview("Undo") {
    PlanDragRescheduleUndoBanner(
        presentation: PlanDragRescheduleUndoPresentation(
            isVisible: true,
            message: "Moved Push A",
            undoTitle: "Undo",
            accessibilityLabel: "Moved Push A. Undo available.",
            accessibilityHint: PlanDragRescheduleEngine.undoHint
        ),
        onUndo: {}
    )
    .padding(.horizontal, 16)
    .carbideScreen()
}

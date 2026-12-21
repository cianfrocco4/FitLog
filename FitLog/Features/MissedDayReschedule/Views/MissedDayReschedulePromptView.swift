//
//  MissedDayReschedulePromptView.swift
//  FitLog
//
//  Compact hairline prompt that opens the before → after reschedule sheet.
//

import SwiftUI

struct MissedDayReschedulePromptView: View {
    let presentation: MissedDayReschedulePromptPresentation
    var onOpen: () -> Void

    var body: some View {
        if presentation.isVisible {
            VStack(alignment: .leading, spacing: 0) {
                hairline
                Button(action: onOpen) {
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(presentation.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(FitlogPalette.primaryText)
                            Text(presentation.subtitle)
                                .font(.caption)
                                .foregroundStyle(FitlogPalette.secondaryText)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(presentation.accessibilityLabel)
                .accessibilityHint(presentation.accessibilityHint)
                .accessibilityAddTraits(.isButton)
                hairline
            }
        }
    }

    private var hairline: some View {
        Rectangle()
            .fill(FitlogPalette.cardBorder)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

#Preview("Missed day prompt") {
    MissedDayReschedulePromptView(
        presentation: MissedDayReschedulePromptPresentation(
            isVisible: true,
            title: "Missed Push Day",
            subtitle: "Mon 14 Dec: Push Day → Rest; Wed 16 Dec: Rest → Push Day",
            accessibilityLabel: "Missed Push Day",
            accessibilityHint: MissedDayReschedulePresentation.promptHint
        ),
        onOpen: {}
    )
    .padding(.horizontal, 16)
    .background(FitlogPalette.canvas)
}

#Preview("Missed day prompt Dark") {
    MissedDayReschedulePromptView(
        presentation: MissedDayReschedulePromptPresentation(
            isVisible: true,
            title: "2 missed sessions",
            subtitle: "Move missed sessions onto open days this week.",
            accessibilityLabel: "2 missed sessions",
            accessibilityHint: MissedDayReschedulePresentation.promptHint
        ),
        onOpen: {}
    )
    .padding(.horizontal, 16)
    .background(FitlogPalette.canvas)
    .preferredColorScheme(.dark)
}

//
//  ConsistencyLockPromptView.swift
//  FitLog
//
//  Hairline Home prompt offering Consistency Lock after missed planned days.
//

import SwiftUI

struct ConsistencyLockPromptView: View {
    let presentation: ConsistencyLockPromptPresentation
    var onOpen: () -> Void
    var onDismiss: () -> Void

    var body: some View {
        if presentation.isVisible {
            VStack(alignment: .leading, spacing: 0) {
                hairline
                VStack(alignment: .leading, spacing: 10) {
                    Button(action: onOpen) {
                        HStack(alignment: .center, spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(presentation.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(FitlogPalette.primaryText)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(presentation.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(FitlogPalette.secondaryText)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(FitlogPalette.secondaryText)
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(presentation.accessibilityLabel)
                    .accessibilityHint(presentation.accessibilityHint)
                    .accessibilityAddTraits(.isButton)

                    HStack(spacing: 16) {
                        Button(presentation.actionTitle, action: onOpen)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(FitlogPalette.accent)
                            .frame(minHeight: 44)
                            .accessibilityLabel(presentation.actionTitle)
                            .accessibilityHint(presentation.accessibilityHint)
                            .accessibilityAddTraits(.isButton)

                        Spacer(minLength: 8)

                        Button(presentation.dismissTitle, action: onDismiss)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(FitlogPalette.secondaryText)
                            .frame(minHeight: 44)
                            .accessibilityLabel(presentation.dismissTitle)
                            .accessibilityHint("Hides this Consistency Lock prompt for the current missed days")
                            .accessibilityAddTraits(.isButton)
                    }
                }
                .padding(.vertical, 8)
                hairline
            }
        }
    }

    private var hairline: some View {
        Rectangle()
            .fill(FitlogPalette.hairline)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview("Consistency Lock prompt") {
    ConsistencyLockPromptView(
        presentation: ConsistencyLockPromptPolicy.presentation(
            missedDayKeys: ["2026-12-21", "2026-12-22"],
            isLockActive: false,
            dismissedDayKeys: nil
        ),
        onOpen: {},
        onDismiss: {}
    )
    .padding(.horizontal, 16)
    .background(FitlogPalette.canvas)
}

#Preview("Consistency Lock prompt dark") {
    ConsistencyLockPromptView(
        presentation: ConsistencyLockPromptPolicy.presentation(
            missedDayKeys: ["2026-12-21", "2026-12-22"],
            isLockActive: false,
            dismissedDayKeys: nil
        ),
        onOpen: {},
        onDismiss: {}
    )
    .padding(.horizontal, 16)
    .background(FitlogPalette.canvas)
    .preferredColorScheme(.dark)
}
#endif

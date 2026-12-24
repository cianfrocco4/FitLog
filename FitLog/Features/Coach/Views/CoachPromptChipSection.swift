//
//  CoachPromptChipSection.swift
//  FitLog
//
//  Action-first Coach launch: four live one-tap prompt chips.
//

import SwiftUI

struct CoachPromptChipSection: View {
    let chips: [CoachPromptChip]
    var isEnabled: Bool = true
    var onSelect: (CoachPromptChip) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Start with a prompt")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FitlogPalette.primaryText)
                .accessibilityAddTraits(.isHeader)

            Text("These use your current training. Tap one to send, or edit a question below.")
                .font(.caption)
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 0) {
                ForEach(Array(chips.enumerated()), id: \.element.id) { index, chip in
                    Button {
                        onSelect(chip)
                    } label: {
                        HStack(alignment: .center, spacing: 12) {
                            Text(chip.title)
                                .font(.body)
                                .foregroundStyle(FitlogPalette.primaryText)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            Image(systemName: "arrow.up.circle")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(FitlogPalette.accent)
                                .accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!isEnabled)
                    .accessibilityLabel(chip.title)
                    .accessibilityHint("Sends this Coach prompt")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier(FitLogA11yID.coachPromptChip(chip.id))

                    if index < chips.count - 1 {
                        Rectangle()
                            .fill(FitlogPalette.cardBorder)
                            .frame(height: 1)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(FitLogA11yID.coachPromptChips)
    }
}

#Preview("Prompt chips") {
    CoachPromptChipSection(
        chips: CoachPromptChipGenerator.chips(for: .empty),
        onSelect: { _ in }
    )
    .padding()
    .carbideScreen()
}

#Preview("Prompt chips dark") {
    CoachPromptChipSection(
        chips: CoachPromptChipGenerator.chips(
            for: CoachPromptChipState(
                lastSessionName: "Push A",
                lastSessionDaysAgo: 1,
                readinessScore: 62,
                readinessBandTitle: "Moderate readiness",
                upcomingWorkoutName: "Pull A",
                isRestDay: false,
                limitationSummary: "Limitations: Shoulder (avoid)",
                sessionsThisWeek: 3,
                hasCompletedSessions: true
            )
        ),
        onSelect: { _ in }
    )
    .padding()
    .carbideScreen()
    .preferredColorScheme(.dark)
}

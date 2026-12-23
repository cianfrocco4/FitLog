//
//  HistoryTodayLoggedCard.swift
//  FitLog
//
//  Compact Overview row confirming today’s workout is already in History.
//

import SwiftUI

struct HistoryTodayLoggedCard: View {
    let recap: HistoryTodayLoggedRecap.Recap

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.title3)
                .foregroundStyle(FitlogPalette.success)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("Logged today")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FitlogPalette.success)
                Text(recap.workoutName)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(FitlogPalette.primaryText)
                    .lineLimit(2)
                if !recap.statsLine.isEmpty {
                    Text(recap.statsLine)
                        .font(.caption)
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 8)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint("Opens this session in History")
        .accessibilityIdentifier(FitLogA11yID.historyTodayLogged)
    }

    private var accessibilityLabel: String {
        var parts = ["Logged today", recap.workoutName]
        if !recap.statsLine.isEmpty {
            parts.append(recap.statsLine)
        }
        return parts.joined(separator: ", ")
    }
}

#Preview("Strength") {
    HistoryTodayLoggedCard(
        recap: HistoryTodayLoggedRecap.Recap(
            id: UUID(),
            workoutName: "Push A",
            durationSeconds: 42 * 60,
            workingSetCount: 18,
            cardioDurationSeconds: 0
        )
    )
    .padding()
}

#Preview("Cardio dark") {
    HistoryTodayLoggedCard(
        recap: HistoryTodayLoggedRecap.Recap(
            id: UUID(),
            workoutName: "Zone 2",
            durationSeconds: 45 * 60,
            workingSetCount: 0,
            cardioDurationSeconds: 45 * 60
        )
    )
    .padding()
    .preferredColorScheme(.dark)
}

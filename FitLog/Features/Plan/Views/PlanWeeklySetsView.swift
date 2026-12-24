//
//  PlanWeeklySetsView.swift
//  FitLog
//

import SwiftUI

struct PlanWeeklySetsView: View {
    let presentation: PlanWeeklySetsPresentation

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(presentation.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.secondaryText)
                .padding(.top, 16)
                .padding(.bottom, 8)
                .accessibilityAddTraits(.isHeader)

            if presentation.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(presentation.emptyTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FitlogPalette.primaryText)
                    Text(presentation.emptyMessage)
                        .font(.caption)
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 12)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(presentation.emptyTitle). \(presentation.emptyMessage)")
            } else {
                ForEach(Array(presentation.rows.enumerated()), id: \.element.id) { index, row in
                    HStack(alignment: .firstTextBaseline) {
                        Text(row.name)
                            .font(.body)
                            .foregroundStyle(FitlogPalette.primaryText)
                        Spacer(minLength: 8)
                        Text(row.setsText)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(FitlogPalette.primaryText)
                            .monospacedDigit()
                    }
                    .padding(.vertical, 12)
                    .frame(minHeight: 44)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(row.accessibilityLabel)

                    if index < presentation.rows.count - 1 {
                        hairline
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(presentation.accessibilityLabel)
        .accessibilityIdentifier(FitLogA11yID.planWeeklySets)
    }

    private var hairline: some View {
        Rectangle()
            .fill(FitlogPalette.cardBorder)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

#Preview("Weekly sets") {
    PlanWeeklySetsView(
        presentation: PlanWeeklySetsPresentation(
            title: PlanWeeklySetsAggregator.title,
            isEmpty: false,
            emptyTitle: PlanWeeklySetsAggregator.emptyTitle,
            emptyMessage: PlanWeeklySetsAggregator.emptyMessage,
            rows: [
                PlanWeeklySetsRow(
                    group: .chest,
                    name: "Chest",
                    sets: 12,
                    setsText: "12",
                    accessibilityLabel: "Chest, 12 planned sets"
                ),
                PlanWeeklySetsRow(
                    group: .back,
                    name: "Back",
                    sets: 10.5,
                    setsText: "10.5",
                    accessibilityLabel: "Back, 10.5 planned sets"
                )
            ],
            accessibilityLabel: "Planned weekly sets. Chest 12, Back 10.5"
        )
    )
    .padding(.horizontal, 20)
    .carbideScreen()
}

#Preview("Empty Dark") {
    PlanWeeklySetsView(presentation: .empty)
        .padding(.horizontal, 20)
        .carbideScreen()
        .preferredColorScheme(.dark)
}

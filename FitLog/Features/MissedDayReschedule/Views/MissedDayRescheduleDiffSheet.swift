//
//  MissedDayRescheduleDiffSheet.swift
//  FitLog
//
//  Robinhood before → after sheet for a missed-day reschedule proposal.
//

import SwiftUI

struct MissedDayRescheduleDiffSheet: View {
    let presentation: MissedDayRescheduleDiffPresentation
    var onApply: () -> Void
    var onDismiss: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(presentation.kindLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .textCase(.uppercase)
                        .tracking(0.6)
                        .accessibilityAddTraits(.isHeader)

                    Text(presentation.summary)
                        .font(.body)
                        .foregroundStyle(FitlogPalette.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8)
                        .padding(.bottom, 16)

                    if presentation.rows.isEmpty {
                        Text(presentation.emptyMessage ?? presentation.summary)
                            .font(.subheadline)
                            .foregroundStyle(FitlogPalette.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        ForEach(Array(presentation.rows.enumerated()), id: \.element.id) { index, row in
                            diffRow(row)
                            if index < presentation.rows.count - 1 {
                                hairline
                            }
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if presentation.canApply {
                    Button(action: onApply) {
                        Text(presentation.applyTitle)
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(FitlogPalette.accent)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(FitlogPalette.canvas)
                    .accessibilityLabel(presentation.applyTitle)
                    .accessibilityHint("Applies this week's reschedule")
                    .accessibilityAddTraits(.isButton)
                }
            }
            .background(FitlogPalette.canvas)
            .navigationTitle(presentation.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", action: onDismiss)
                        .accessibilityHint("Dismisses the reschedule preview")
                        .carbideToolbarTextButton()
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(presentation.accessibilityLabel)
        }
        .presentationDetents([.medium, .large])
    }

    private func diffRow(_ row: MissedDayRescheduleDiffRowPresentation) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(row.weekdayLabel)
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.secondaryText)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(row.beforeName)
                    .font(.body)
                    .foregroundStyle(FitlogPalette.secondaryText)
                Image(systemName: "arrow.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
                Text(row.afterName)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(FitlogPalette.primaryText)
                Spacer(minLength: 0)
            }
            if let note = row.recoveryNote {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(FitlogPalette.caution)
            }
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(row.accessibilityLabel)
    }

    private var hairline: some View {
        Rectangle()
            .fill(FitlogPalette.cardBorder)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

#Preview("Reschedule diff") {
    MissedDayRescheduleDiffSheet(
        presentation: MissedDayRescheduleDiffPresentation(
            title: "Reschedule",
            summary: "Mon 14 Dec: Push Day → Rest; Wed 16 Dec: Rest → Push Day",
            kindLabel: "Move to an open day",
            rows: [
                MissedDayRescheduleDiffRowPresentation(
                    id: "2026-12-14",
                    weekdayLabel: "Mon 14 Dec",
                    beforeName: "Push Day",
                    afterName: "Rest",
                    summary: "Mon 14 Dec: Push Day → Rest",
                    recoveryNote: nil,
                    accessibilityLabel: "Mon 14 Dec: Push Day → Rest"
                ),
                MissedDayRescheduleDiffRowPresentation(
                    id: "2026-12-16",
                    weekdayLabel: "Wed 16 Dec",
                    beforeName: "Rest",
                    afterName: "Push Day",
                    summary: "Wed 16 Dec: Rest → Push Day",
                    recoveryNote: "Recovery warning clears",
                    accessibilityLabel: "Wed 16 Dec: Rest → Push Day. Recovery warning clears"
                )
            ],
            applyTitle: "Apply",
            canApply: true,
            emptyMessage: nil,
            accessibilityLabel: "Move to an open day"
        ),
        onApply: {},
        onDismiss: {}
    )
}

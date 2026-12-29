//
//  PlanProgramsRoutinesView.swift
//  FitLog
//

import SwiftUI

struct PlanProgramsRoutinesView: View {
    let presentation: PlanProgramsRoutinesPresentation
    var onSelectRow: (PlanProgramsRowPresentation) -> Void
    var onBuildProgram: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if presentation.isEmpty {
                emptyState
            }

            section(title: "Program", rows: presentation.programRows)
            if !presentation.splitRows.isEmpty {
                section(title: "Splits", rows: presentation.splitRows)
            }
            if !presentation.templateRows.isEmpty {
                section(title: "Templates", rows: presentation.templateRows)
            }

            PlanWeeklySetsView(presentation: presentation.weeklySets)
                .padding(.horizontal, 16)
        }
        .accessibilityIdentifier(FitLogA11yID.planProgramsList)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(presentation.emptyTitle)
                .font(.title3.weight(.semibold))
                .foregroundStyle(FitlogPalette.primaryText)
                .accessibilityAddTraits(.isHeader)
            Text(presentation.emptyMessage)
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Button(ProgramBuilderCopy.emptyHeroActionTitle, action: onBuildProgram)
                .buttonStyle(.borderedProminent)
                .frame(minHeight: 44)
                .accessibilityHint("Opens the program builder")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func section(title: String, rows: [PlanProgramsRowPresentation]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.secondaryText)
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 4)
                .accessibilityAddTraits(.isHeader)

            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                Button {
                    onSelectRow(row)
                } label: {
                    HStack(alignment: .center, spacing: 12) {
                        Image(systemName: row.systemImage)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(FitlogPalette.accent)
                            .frame(width: 28, height: 28)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.title)
                                .font(.body)
                                .foregroundStyle(FitlogPalette.primaryText)
                            Text(row.subtitle)
                                .font(.caption)
                                .foregroundStyle(FitlogPalette.secondaryText)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(row.accessibilityLabel)
                .accessibilityHint(row.accessibilityHint)

                if index < rows.count - 1 {
                    Rectangle()
                        .fill(FitlogPalette.cardBorder)
                        .frame(height: 1)
                        .padding(.leading, 56)
                        .accessibilityHidden(true)
                }
            }
        }
    }
}

#Preview("Programs") {
    PlanProgramsRoutinesView(
        presentation: PlanProgramsRoutinesPresentation.make(
            dynamicProgramName: "Upper / Lower",
            dynamicBlockSummary: "Block 1 of 3 · Week 2",
            cycleWorkoutNames: [(UUID(), "Upper A"), (UUID(), "Lower A")],
            splitPresets: [(UUID(), "Push Pull Legs", 3)],
            templates: [(UUID(), "Push A", 6)],
            weeklySets: .empty
        ),
        onSelectRow: { _ in },
        onBuildProgram: {}
    )
    .carbideScreen()
}

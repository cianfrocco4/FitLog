//
//  MuscleVolumeRecoveryCardView.swift
//  FitLog
//
//  Scannable weekly working-set and recovery card for History / Trends.
//

import SwiftUI

struct MuscleVolumeRecoveryCardView: View {
    let presentation: MuscleVolumeRecoveryCardPresentation

    var body: some View {
        HistoryChartCard(title: presentation.title) {
            VStack(alignment: .leading, spacing: 10) {
                Text(presentation.windowLabel)
                    .carbideCaption()
                    .foregroundStyle(.secondary)

                if presentation.isEmpty {
                    emptyState
                } else {
                    ForEach(presentation.rows) { row in
                        MuscleVolumeRecoveryRowView(row: row)
                    }
                    Text(presentation.disclaimer)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(presentation.title)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(presentation.emptyTitle)
                .font(.subheadline.weight(.semibold))
            Text(presentation.emptyMessage)
                .carbideCaption()
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, CarbideSpacing.xxs)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(presentation.emptyTitle). \(presentation.emptyMessage)")
    }
}

private struct MuscleVolumeRecoveryRowView: View {
    let row: MuscleVolumeRecoveryRowPresentation

    var body: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
            HStack(alignment: .firstTextBaseline, spacing: CarbideSpacing.xs) {
                Text(row.name)
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: CarbideSpacing.xs)
                Text("\(row.setsText) sets")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(row.zoneLabel)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(zoneColor.opacity(0.16), in: Capsule())
                    .foregroundStyle(zoneColor)
            }
            HStack(spacing: CarbideSpacing.xs) {
                Text(row.recoveryLabel)
                    .carbideCaption()
                    .foregroundStyle(recoveryColor)
                if let hours = row.hoursSinceText {
                    Text(hours)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                Spacer(minLength: 0)
            }
            Text(row.landmarksText)
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(row.accessibilityLabel)
    }

    private var zoneColor: Color {
        switch row.zone {
        case .belowMEV: return FitlogPalette.caution
        case .productive: return FitlogPalette.success
        case .high: return Color.orange
        case .aboveMRV: return Color.red
        }
    }

    private var recoveryColor: Color {
        switch row.recoveryState {
        case .recovered: return FitlogPalette.success
        case .recovering: return FitlogPalette.caution
        case .fatigued: return Color.orange
        }
    }
}

#Preview("Empty") {
    List {
        MuscleVolumeRecoveryCardView(
            presentation: MuscleVolumeRecoveryCardPresentation(
                title: "Weekly volume & recovery",
                windowLabel: "Last 7 days",
                isEmpty: true,
                emptyTitle: "No recent sessions",
                emptyMessage: "Finish a workout to see weekly working sets and recovery by muscle group.",
                rows: [],
                disclaimer: ReadinessDailyPlanAdjustment.medicalFooter
            )
        )
    }
}

#Preview("Populated dark") {
    List {
        MuscleVolumeRecoveryCardView(
            presentation: MuscleVolumeRecoveryCardPresentation(
                title: "Weekly volume & recovery",
                windowLabel: "Last 7 days",
                isEmpty: false,
                emptyTitle: "No recent sessions",
                emptyMessage: "",
                rows: [
                    MuscleVolumeRecoveryRowPresentation(
                        group: .chest,
                        name: "Chest",
                        setsText: "10",
                        zoneLabel: "MAV",
                        zone: .productive,
                        recoveryLabel: "Recently trained — 3h ago",
                        recoveryState: .fatigued,
                        hoursSinceText: "3h since last trained",
                        landmarksText: "MEV 8 · MAV 18 · MRV 22",
                        accessibilityLabel: "Chest, 10 working sets"
                    )
                ],
                disclaimer: ReadinessDailyPlanAdjustment.medicalFooter
            )
        )
    }
    .preferredColorScheme(.dark)
}

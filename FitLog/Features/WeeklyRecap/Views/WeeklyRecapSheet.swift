//
//  WeeklyRecapSheet.swift
//  FitLog
//
//  Native half-sheet for the Sunday weekly recap and momentum share.
//

import SwiftUI

struct WeeklyRecapSheet: View {
    let recap: WeeklyRecap
    let displayUnit: WeightDisplayUnit
    var onDismiss: () -> Void

    @State private var showSharePreview = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(recap.headline)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(FitlogPalette.primaryText)
                        .accessibilityAddTraits(.isHeader)
                    if !recap.weekRangeLine().isEmpty {
                        Text(recap.weekRangeLine())
                            .font(.subheadline)
                            .foregroundStyle(FitlogPalette.secondaryText)
                    }

                    recapRow(recap.sessionsLine)
                    hairline
                    recapRow(recap.volumeLine)
                    hairline
                    recapRow(recap.prLine)
                    hairline
                    recapRow(recap.musclesLine)
                    hairline
                    recapRow(recap.streakLine)
                    if let consistency = recap.consistencyLine {
                        hairline
                        recapRow(consistency)
                    }

                    Button {
                        showSharePreview = true
                    } label: {
                        Label("Share momentum card", systemImage: "square.and.arrow.up")
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.carbideProminent)
                    .accessibilityIdentifier(FitLogA11yID.weeklyRecapShare)
                    .accessibilityHint("Opens the shareable weekly momentum card")
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(FitlogPalette.canvas)
            .navigationTitle("Weekly recap")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDismiss)
                        .accessibilityHint("Closes the weekly recap")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(FitlogPalette.canvas)
        .accessibilityIdentifier(FitLogA11yID.weeklyRecapSheet)
        .sheet(isPresented: $showSharePreview) {
            WeeklyMomentumSharePreviewSheet(recap: recap, displayUnit: displayUnit)
        }
    }

    private func recapRow(_ text: String) -> some View {
        Text(text)
            .font(.body)
            .foregroundStyle(FitlogPalette.primaryText)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(text)
    }

    private var hairline: some View {
        Rectangle()
            .fill(FitlogPalette.hairline)
            .frame(height: 1)
    }
}

#if DEBUG
#Preview("Weekly recap") {
    WeeklyRecapSheet(
        recap: WeeklyRecap(
            weekKey: "2026-W52",
            weekStart: Calendar(identifier: .iso8601).date(from: DateComponents(year: 2026, month: 12, day: 21)) ?? Date(),
            weekEndExclusive: Calendar(identifier: .iso8601).date(from: DateComponents(year: 2026, month: 12, day: 28)) ?? Date(),
            sessionsCompleted: 4,
            sessionsPlanned: 5,
            volumeLbRep: 12_400,
            volumePriorWeekLbRep: 11_000,
            volumeDeltaFraction: 0.127,
            prCount: 2,
            prHighlight: "Bench Press 185 lb",
            topMuscles: [
                WeeklyRecapMuscleShare(name: "Chest", volumeLbRep: 4000),
                WeeklyRecapMuscleShare(name: "Lats", volumeLbRep: 3200)
            ],
            dayStreak: 12,
            consistencyLockActive: false,
            consistencyLockReasonTitle: nil,
            isEmptyWeek: false,
            headline: "Weekly recap",
            sessionsLine: "4 of 5 planned sessions.",
            volumeLine: "Volume 12,400 lb, up 13% vs last week.",
            prLine: "2 PRs · Bench Press 185 lb",
            musclesLine: "Top muscles: Chest, Lats.",
            streakLine: "12-day streak.",
            consistencyLine: nil
        ),
        displayUnit: .pounds,
        onDismiss: {}
    )
}
#endif

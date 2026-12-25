//
//  WeeklyRecapHomeBanner.swift
//  FitLog
//
//  Dismissible Home row for a newly available Sunday recap.
//

import SwiftUI

struct WeeklyRecapHomeBanner: View {
    let recap: WeeklyRecap
    var onOpen: () -> Void
    var onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Button(action: onOpen) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Weekly recap available")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(FitlogPalette.primaryText)
                            .multilineTextAlignment(.leading)
                        Text(recap.listDetailLine())
                            .font(.caption)
                            .foregroundStyle(FitlogPalette.secondaryText)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 12)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Weekly recap available. \(recap.listDetailLine())")
            .accessibilityHint("Opens the weekly recap")
            .accessibilityAddTraits(.isButton)

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss weekly recap")
            .accessibilityHint("Hides this week's recap banner")
            .accessibilityIdentifier(FitLogA11yID.weeklyRecapBannerDismiss)
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(FitlogPalette.hairline)
                .frame(height: 1)
        }
        .accessibilityIdentifier(FitLogA11yID.weeklyRecapBanner)
    }
}

#if DEBUG
#Preview("Home banner") {
    WeeklyRecapHomeBanner(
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
            topMuscles: [],
            dayStreak: 12,
            consistencyLockActive: false,
            consistencyLockReasonTitle: nil,
            isEmptyWeek: false,
            headline: "Weekly recap",
            sessionsLine: "4 of 5 planned sessions.",
            volumeLine: "Volume 12,400 lb, up 13% vs last week.",
            prLine: "2 PRs",
            musclesLine: "Top muscles: Chest, Lats.",
            streakLine: "12-day streak.",
            consistencyLine: nil
        ),
        onOpen: {},
        onDismiss: {}
    )
    .padding()
    .carbideScreen()
    .preferredColorScheme(.dark)
}
#endif

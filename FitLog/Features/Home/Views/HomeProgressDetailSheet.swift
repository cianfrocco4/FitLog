//
//  HomeProgressDetailSheet.swift
//  FitLog
//
//  Secondary Home progress details, opened from the Home utility menu.
//

import Charts
import SwiftUI

struct HomeProgressDetailSheet: View {
    let summary: HomeProgressSummary
    var weekInReviewSessions: Int = 0
    var weekInReviewSubtitle: String = ""
    var weekInReviewDetail: String? = nil
    var weekInReviewMetGoal: Bool = false
    var readinessTrendSummaries: [String] = []
    var onSeeStats: (() -> Void)?
    var onDismiss: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: CarbideSpacing.md) {
                    HStack(spacing: 10) {
                        statTile(
                            title: "Strength",
                            value: "\(summary.strengthScore.score)",
                            systemImage: "bolt.fill",
                            accent: strengthDeltaColor(summary.strengthScore),
                            subtitle: strengthScoreDeltaLine(summary.strengthScore)
                        )
                        statTile(
                            title: "PRs (week)",
                            value: "\(summary.weeklyPRCount)",
                            systemImage: "trophy.fill",
                            accent: summary.weeklyPRCount > 0 ? FitlogPalette.highlight : .secondary,
                            subtitle: summary.weeklyPRCount == 0 ? "Keep pushing" : "New records"
                        )
                        statTile(
                            title: "Streak",
                            value: "\(summary.dayStreak)d",
                            systemImage: "flame.fill",
                            accent: summary.dayStreak > 0 ? FitlogPalette.highlight : .secondary,
                            subtitle: summary.weekStreak > 0 ? "\(summary.weekStreak)w consistency" : "Build momentum"
                        )
                    }

                    if summary.weeklyCardioMinutes > 0 || summary.cardioDistanceKm > 0.01 {
                        statTile(
                            title: "Cardio",
                            value: "\(summary.weeklyCardioMinutes)m",
                            systemImage: "figure.run",
                            accent: FitlogPalette.chartSecondary,
                            subtitle: summary.cardioDistanceKm >= 0.1
                                ? String(format: "%.1f km this week", summary.cardioDistanceKm)
                                : "\(summary.cardioStreakDays)d cardio streak"
                        )
                    }

                    strengthTrendSparkline(summary.strengthScore.trend)

                    if let unlocked = summary.latestUnlockedMilestone {
                        Label("Latest: \(unlocked.label)", systemImage: "rosette")
                            .font(.subheadline)
                            .foregroundStyle(FitlogPalette.secondaryText)
                    } else if let next = summary.nextMilestone {
                        Label("Next: \(next.label)", systemImage: "flag.checkered")
                            .font(.subheadline)
                            .foregroundStyle(FitlogPalette.secondaryText)
                    }

                    if HomeWeekInReviewPolicy.shouldShow(sessionsThisWeek: weekInReviewSessions) {
                        WeeklyInsightCard(
                            readinessTrendSummaries: readinessTrendSummaries,
                            sessionsThisWeek: weekInReviewSessions,
                            recapSubtitle: weekInReviewSubtitle,
                            recapDetail: weekInReviewDetail,
                            metWeeklyGoal: weekInReviewMetGoal
                        )
                    }

                    if let onSeeStats {
                        Button("See stats", action: onSeeStats)
                            .buttonStyle(.borderedProminent)
                            .accessibilityHint("Opens the History tab for more analytics")
                    }
                }
                .padding(CarbideSpacing.lg)
            }
            .background(FitlogPalette.canvas)
            .navigationTitle("Progress")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDismiss)
                        .carbideToolbarTextButton()
                }
            }
        }
        .accessibilityIdentifier("home.progress.sheet")
    }

    private func statTile(title: String, value: String, systemImage: String, accent: Color, subtitle: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(accent)
            Text(value)
                .font(.headline.weight(.semibold))
                .minimumScaleFactor(0.8)
                .lineLimit(1)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(10)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(value), \(subtitle)")
    }

    private func strengthDeltaColor(_ summary: StrengthScoreSummary) -> Color {
        guard let delta = summary.delta else { return FitlogPalette.chartPrimary }
        if delta > 0 { return FitlogPalette.success }
        if delta < 0 { return FitlogPalette.caution }
        return .secondary
    }

    private func strengthScoreDeltaLine(_ summary: StrengthScoreSummary) -> String {
        guard let delta = summary.delta else { return "No prior period" }
        if delta == 0 { return "Flat vs prior" }
        return delta > 0 ? "+\(delta) vs prior" : "\(delta) vs prior"
    }

    @ViewBuilder
    private func strengthTrendSparkline(_ trend: [StrengthScorePoint]) -> some View {
        let hasAny = trend.contains { $0.score > 0 }
        if hasAny {
            VStack(alignment: .leading, spacing: 6) {
                Text("8-week strength trend")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Chart(trend) { pt in
                    AreaMark(
                        x: .value("Week", pt.weekStart),
                        y: .value("Score", pt.score)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [FitlogPalette.chartPrimary.opacity(0.35), FitlogPalette.chartPrimary.opacity(0.06)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    LineMark(
                        x: .value("Week", pt.weekStart),
                        y: .value("Score", pt.score)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(FitlogPalette.chartPrimary)
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading)
                }
                .frame(height: 120)
            }
        }
    }
}

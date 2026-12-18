//
//  WorkoutShareCardView.swift
//  FitLog
//
//  On-device share card. The gradient fills the export frame so corners stay opaque.
//

import SwiftUI

struct WorkoutShareCardView: View {
    let summary: WorkoutCompletionSummary
    let displayUnit: WeightDisplayUnit
    let variant: ShareCardVariant
    let format: ShareCardFormat
    var opaqueBackground: Bool = true

    private var resolvedVariant: ShareCardVariant {
        if variant == .milestone, summary.shareMilestone == nil {
            return .summary
        }
        return variant
    }

    private var showsOpaqueBackground: Bool {
        opaqueBackground || format != .story9x16
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: contentSpacing) {
                switch resolvedVariant {
                case .summary:
                    summaryContent
                case .prCelebration:
                    prContent
                case .milestone:
                    milestoneContent
                }
            }
            Spacer(minLength: 8)
            footer
                .layoutPriority(1)
        }
        .padding(format.contentInsets)
        .frame(width: format.pointSize.width, height: format.pointSize.height, alignment: .topLeading)
        .background(background)
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    // MARK: - Variants

    private var summaryContent: some View {
        VStack(alignment: .leading, spacing: contentSpacing) {
            header
            Text(summary.workoutName)
                .font(.system(size: titleSize, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            heroStats
            exerciseBlock
        }
    }

    private var prContent: some View {
        VStack(alignment: .leading, spacing: contentSpacing) {
            prBadge
            prHero
            Text(summary.shareSecondaryLine(displayUnit: displayUnit))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.88))
                .lineLimit(3)
                .minimumScaleFactor(0.75)
            if format.exerciseRowLimit(for: .prCelebration) > 0 {
                exerciseBlock
            }
        }
    }

    private var milestoneContent: some View {
        let milestone = summary.shareMilestone
        return VStack(alignment: .leading, spacing: contentSpacing) {
            Text(AppBrand.name)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.78))
            Text(milestone.map { "\($0.value)" } ?? "")
                .font(.system(size: milestoneNumberSize, weight: .bold))
                .foregroundStyle(.white)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(milestone?.label ?? "")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white.opacity(0.82))
            VStack(alignment: .leading, spacing: 2) {
                Text(summary.workoutName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                if let completedAt = summary.completedAt {
                    Text(WorkoutShareFormatting.sessionDate(completedAt))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
            heroStats
        }
    }

    // MARK: - Pieces

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(AppBrand.name)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.78))
            Spacer(minLength: 8)
            if let completedAt = summary.completedAt {
                Text(WorkoutShareFormatting.sessionDate(completedAt))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
            }
        }
    }

    private var prBadge: some View {
        HStack(spacing: 6) {
            Image(systemName: "trophy.fill")
                .font(.system(size: 13, weight: .bold))
            Text("NEW PR")
                .font(.system(size: 13, weight: .bold))
        }
        .foregroundStyle(.black)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.yellow))
        .accessibilityLabel("New personal record")
    }

    private var prHero: some View {
        let highlights = summary.personalRecordHighlights
        let visible = Array(highlights.prefix(3))
        let hidden = highlights.count - visible.count
        return VStack(alignment: .leading, spacing: 6) {
            if let first = visible.first {
                Text(first)
                    .font(.system(size: prHeroSize, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
                ForEach(Array(visible.dropFirst().enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(2)
                }
            } else {
                Text(fallbackPRTitle)
                    .font(.system(size: prHeroSize, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
            }
            if hidden > 0 {
                Text(WorkoutShareFormatting.morePRsPhrase(hiddenCount: hidden))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.65))
            }
        }
    }

    private var fallbackPRTitle: String {
        summary.personalRecordCount == 1
            ? "1 personal record"
            : "\(summary.personalRecordCount) personal records"
    }

    @ViewBuilder
    private var heroStats: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(statItems) { item in
                statPill(title: item.title, value: item.value)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private var exerciseBlock: some View {
        let limit = format.exerciseRowLimit(for: resolvedVariant)
        let rows = Array(summary.exerciseBreakdown.prefix(limit))
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Exercises")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                ForEach(rows) { row in
                    exerciseRow(row)
                }
                let hidden = summary.exerciseBreakdown.count - rows.count
                if hidden > 0 {
                    Text("+ \(hidden) more")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
        }
    }

    private func exerciseRow(_ row: WorkoutCompletionExerciseLine) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(row.exerciseName)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(1)
            Spacer(minLength: 6)
            if row.newPRSetCount > 0 {
                Text("PR")
                    .font(.system(size: 9, weight: .bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.yellow.opacity(0.95)))
                    .foregroundStyle(.black)
                    .accessibilityLabel("Personal record")
            }
            Text(exerciseDetail(row))
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private var footer: some View {
        HStack(alignment: .bottom, spacing: 8) {
            Text(ShareCardCopy.footerBrand)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 1) {
                Text(ShareCardCopy.footerStoreLine)
                    .font(.system(size: ShareCardCopy.minimumFooterPointSize, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(ShareCardCopy.footerSearchLine)
                    .font(.system(size: ShareCardCopy.minimumFooterPointSize, weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var background: some View {
        Group {
            if showsOpaqueBackground {
                LinearGradient(
                    colors: [ShareCardCopy.gradientTop, ShareCardCopy.gradientBottom],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            } else {
                Color.clear
            }
        }
    }

    // MARK: - Stats

    private struct StatItem: Identifiable {
        let title: String
        let value: String
        var id: String { title }
    }

    private var statItems: [StatItem] {
        let time = StatItem(title: "Time", value: summary.durationFormatted)
        if summary.cardioSegmentCount > 0 && summary.totalSets == 0 {
            var items = [
                time,
                StatItem(
                    title: "Cardio",
                    value: CardioMetricsCalculator.formatDuration(seconds: summary.totalCardioDurationSeconds)
                )
            ]
            if summary.totalCardioDistanceMeters > 0 {
                items.append(
                    StatItem(
                        title: "Distance",
                        value: CardioMetricsCalculator.formatDistance(meters: summary.totalCardioDistanceMeters)
                    )
                )
            }
            return items
        }

        var items = [
            time,
            StatItem(title: "Sets", value: "\(summary.totalSets)"),
            StatItem(
                title: "Volume",
                value: WorkoutShareFormatting.volume(storedPounds: summary.totalVolumePounds, unit: displayUnit)
            )
        ]
        if summary.cardioSegmentCount > 0 {
            items.append(
                StatItem(
                    title: "Cardio",
                    value: CardioMetricsCalculator.formatDuration(seconds: summary.totalCardioDurationSeconds)
                )
            )
        }
        return items
    }

    private func statPill(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased())
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.white.opacity(0.55))
                .lineLimit(1)
            Text(value)
                .font(.system(size: statValueSize, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(statAccessibilityLabel(title: title, value: value))
    }

    private func statAccessibilityLabel(title: String, value: String) -> String {
        let spoken = title == "Sets" ? "Working sets" : title
        return "\(spoken), \(value)"
    }

    private func exerciseDetail(_ row: WorkoutCompletionExerciseLine) -> String {
        if let cardio = row.cardioSummary {
            return cardio
        }
        let volume = WorkoutShareFormatting.volume(storedPounds: row.volumePounds, unit: displayUnit)
        return "\(row.workingSetCount)× · \(volume)"
    }

    // MARK: - Metrics

    private var contentSpacing: CGFloat {
        format == .square1x1 ? 8 : 12
    }

    private var titleSize: CGFloat {
        switch format {
        case .story9x16: return 28
        case .portrait4x5: return 26
        case .square1x1: return 22
        }
    }

    private var prHeroSize: CGFloat {
        switch format {
        case .story9x16: return 28
        case .portrait4x5: return 24
        case .square1x1: return 20
        }
    }

    private var milestoneNumberSize: CGFloat {
        switch format {
        case .story9x16: return 92
        case .portrait4x5: return 76
        case .square1x1: return 64
        }
    }

    private var statValueSize: CGFloat {
        format == .square1x1 ? 13 : 15
    }

    private var accessibilitySummary: String {
        switch resolvedVariant {
        case .summary:
            return "\(summary.workoutName). \(summary.shareCaption(displayUnit: displayUnit))"
        case .prCelebration:
            return "New personal record. \(summary.shareCaption(displayUnit: displayUnit))"
        case .milestone:
            let milestone = summary.shareMilestone
            let headline = milestone.map { "\($0.value) \($0.label)" } ?? summary.workoutName
            return "\(headline). \(summary.shareCaption(displayUnit: displayUnit))"
        }
    }
}

#Preview("Summary") {
    WorkoutShareCardView(
        summary: WorkoutShareCardPreviewData.strength,
        displayUnit: .pounds,
        variant: .summary,
        format: .portrait4x5
    )
}

#Preview("PR") {
    WorkoutShareCardView(
        summary: WorkoutShareCardPreviewData.withPRs,
        displayUnit: .kilograms,
        variant: .prCelebration,
        format: .story9x16
    )
}

#Preview("Milestone") {
    WorkoutShareCardView(
        summary: WorkoutShareCardPreviewData.milestone,
        displayUnit: .pounds,
        variant: .milestone,
        format: .square1x1
    )
}

enum WorkoutShareCardPreviewData {
    static let strength = WorkoutCompletionSummary(
        id: UUID(),
        workoutName: "Push Day",
        durationSeconds: 2700,
        totalSets: 18,
        totalVolumePounds: 12_500,
        exercisesWithSets: 5,
        totalResolvedExercises: 6,
        personalRecordCount: 0,
        exerciseBreakdown: sampleExercises(prOnFirst: false),
        personalRecordHighlights: [],
        totalCardioDurationSeconds: 0,
        totalCardioDistanceMeters: 0,
        cardioSegmentCount: 0,
        completedAt: Date(timeIntervalSince1970: 1_766_000_000),
        dayStreak: 3,
        weekStreak: 2
    )

    static let withPRs = WorkoutCompletionSummary(
        id: UUID(),
        workoutName: "Legs",
        durationSeconds: 3200,
        totalSets: 14,
        totalVolumePounds: 18_400,
        exercisesWithSets: 4,
        totalResolvedExercises: 4,
        personalRecordCount: 3,
        exerciseBreakdown: sampleExercises(prOnFirst: true),
        personalRecordHighlights: [
            "Back Squat — Max weight",
            "Back Squat — Estimated 1RM",
            "Romanian Deadlift — Max weight",
            "Leg Press — Max volume"
        ],
        totalCardioDurationSeconds: 0,
        totalCardioDistanceMeters: 0,
        cardioSegmentCount: 0,
        completedAt: Date(timeIntervalSince1970: 1_766_000_000),
        dayStreak: 30,
        weekStreak: 8
    )

    static let milestone = WorkoutCompletionSummary(
        id: UUID(),
        workoutName: "Easy Run",
        durationSeconds: 1800,
        totalSets: 0,
        totalVolumePounds: 0,
        exercisesWithSets: 1,
        totalResolvedExercises: 1,
        personalRecordCount: 0,
        exerciseBreakdown: [],
        personalRecordHighlights: [],
        totalCardioDurationSeconds: 1800,
        totalCardioDistanceMeters: 5000,
        cardioSegmentCount: 1,
        completedAt: Date(timeIntervalSince1970: 1_766_000_000),
        dayStreak: 30,
        weekStreak: 6
    )

    private static func sampleExercises(prOnFirst: Bool) -> [WorkoutCompletionExerciseLine] {
        [
            WorkoutCompletionExerciseLine(
                exerciseName: "Back Squat",
                workingSetCount: 4,
                volumePounds: 3200,
                newPRSetCount: prOnFirst ? 1 : 0
            ),
            WorkoutCompletionExerciseLine(
                exerciseName: "Bench Press",
                workingSetCount: 4,
                volumePounds: 2400,
                newPRSetCount: 0
            ),
            WorkoutCompletionExerciseLine(
                exerciseName: "Romanian Deadlift",
                workingSetCount: 3,
                volumePounds: 2100,
                newPRSetCount: 0
            )
        ]
    }
}

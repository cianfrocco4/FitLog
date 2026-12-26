//
//  WorkoutShareCardView.swift
//  FitLog
//
//  On-device Carbide share card. The obsidian fill covers the export frame so corners stay opaque.
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct WorkoutShareCardView: View {
    let summary: WorkoutCompletionSummary
    let displayUnit: WeightDisplayUnit
    let variant: ShareCardVariant
    let format: ShareCardFormat
    var opaqueBackground: Bool = true
    var includeReadiness: Bool = false
    var showQRCode: Bool = ShareCardCopy.showQRCodeByDefault

    private var resolvedVariant: ShareCardVariant {
        if variant == .milestone, summary.shareMilestone == nil {
            return .summary
        }
        return variant
    }

    private var showsOpaqueBackground: Bool {
        opaqueBackground || format != .story9x16
    }

    private var readinessScore: Int? {
        ShareCardReadiness.displayedScore(optIn: includeReadiness, score: summary.readinessScore)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: resolvedVariant == .prCelebration ? .center : .leading, spacing: contentSpacing) {
                switch resolvedVariant {
                case .summary:
                    summaryContent
                case .prCelebration:
                    prContent
                case .milestone:
                    milestoneContent
                }
            }
            .frame(maxWidth: .infinity, alignment: resolvedVariant == .prCelebration ? .center : .leading)
            Spacer(minLength: CarbideSpacing.xs)
            footer
                .layoutPriority(1)
        }
        .padding(format.contentInsets)
        .frame(width: format.pointSize.width, height: format.pointSize.height, alignment: .topLeading)
        .background(background)
        .overlay { frameOverlay }
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier(FitLogA11yID.shareCard)
        .accessibilityLabel(accessibilitySummary)
    }

    // MARK: - Variants

    private var summaryContent: some View {
        VStack(alignment: .leading, spacing: contentSpacing) {
            header
            Text(summary.workoutName)
                .font(.system(size: titleSize, weight: .bold))
                .foregroundStyle(FitlogPalette.titanium)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            heroStats
            exerciseBlock
        }
    }

    private var prContent: some View {
        VStack(spacing: contentSpacing) {
            prBadge
            Text(prExerciseTitle)
                .font(.system(size: format == .square1x1 ? 13 : 16, weight: .semibold))
                .tracking(1.6)
                .foregroundStyle(FitlogPalette.titanium)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            Text(prHeroLine)
                .font(.system(size: prHeroSize, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(metallicText)
                .shadow(color: .black.opacity(0.45), radius: 0, y: 2)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.55)
            iceDivider
            posterStats
            if format.exerciseRowLimit(for: .prCelebration) > 0 {
                exerciseBlock
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var milestoneContent: some View {
        let milestone = summary.shareMilestone
        return VStack(alignment: .leading, spacing: contentSpacing) {
            Text(milestone.map { "\($0.value)" } ?? "")
                .font(.system(size: milestoneNumberSize, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(metallicText)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text((milestone?.label ?? "").uppercased())
                .font(.system(size: 16, weight: .semibold))
                .tracking(1.2)
                .foregroundStyle(ShareCardCopy.amber)
            VStack(alignment: .leading, spacing: 2) {
                Text(summary.workoutName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(FitlogPalette.titanium)
                    .lineLimit(2)
                if let completedAt = summary.completedAt {
                    Text(WorkoutShareFormatting.sessionDate(completedAt))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(FitlogPalette.steel)
                }
            }
            heroStats
        }
    }

    // MARK: - Pieces

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: CarbideSpacing.xs) {
            Text(AppBrand.wordmark)
                .font(.system(size: 12, weight: .semibold))
                .tracking(1.6)
                .foregroundStyle(FitlogPalette.titanium.opacity(0.9))
            Spacer(minLength: CarbideSpacing.xs)
            if let completedAt = summary.completedAt {
                Text(WorkoutShareFormatting.sessionDate(completedAt))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(FitlogPalette.steel)
                    .lineLimit(1)
            }
        }
    }

    private var prBadge: some View {
        Text("NEW PR")
            .font(.system(size: 12, weight: .bold))
            .tracking(1.5)
            .foregroundStyle(ShareCardCopy.amber)
            .padding(.horizontal, 18)
            .padding(.vertical, 7)
            .background(
                ChamferedHexagon()
                    .stroke(ShareCardCopy.amber, lineWidth: 1.4)
            )
            .accessibilityLabel("New personal record")
    }

    private var prExerciseTitle: String {
        if let hero = summary.prHero {
            return hero.exerciseName.uppercased()
        }
        if let first = summary.personalRecordHighlights.first {
            let name = first.split(separator: "—").first.map(String.init) ?? first
            return name.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        }
        return summary.workoutName.uppercased()
    }

    private var prHeroLine: String {
        if let hero = summary.prHero, let pounds = hero.weightPounds, let reps = hero.reps {
            return WorkoutShareFormatting.heroLoad(weightPounds: pounds, reps: reps, unit: displayUnit)
        }
        if let hero = summary.prHero {
            return hero.fallbackDetail
        }
        return summary.personalRecordHighlights.first ?? fallbackPRTitle
    }

    private var fallbackPRTitle: String {
        summary.personalRecordCount == 1
            ? "1 personal record"
            : "\(summary.personalRecordCount) personal records"
    }

    private var iceDivider: some View {
        Rectangle()
            .fill(ShareCardCopy.ice)
            .frame(height: 1.5)
            .shadow(color: ShareCardCopy.ice.opacity(0.85), radius: 6, y: 0)
            .padding(.vertical, 2)
            .accessibilityHidden(true)
    }

    private var posterStats: some View {
        posterStatsText
            .font(.system(size: format == .square1x1 ? 11 : 12, weight: .semibold))
            .monospacedDigit()
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.7)
    }

    private var posterStatsText: Text {
        let base: Text
        if summary.totalSets == 0, summary.cardioSegmentCount > 0 {
            var line = Text(CardioMetricsCalculator.formatDuration(seconds: summary.totalCardioDurationSeconds))
                .foregroundStyle(FitlogPalette.titanium)
            if summary.totalCardioDistanceMeters > 0 {
                line = line
                    + Text("  ·  ").foregroundStyle(FitlogPalette.steel)
                    + Text(CardioMetricsCalculator.formatDistance(meters: summary.totalCardioDistanceMeters))
                    .foregroundStyle(FitlogPalette.titanium)
            }
            base = line
        } else {
            base = Text(WorkoutShareFormatting.posterVolume(storedPounds: summary.totalVolumePounds, unit: displayUnit))
                .foregroundStyle(FitlogPalette.titanium)
                + Text("  ·  ").foregroundStyle(FitlogPalette.steel)
                + Text(WorkoutShareFormatting.posterMinutes(summary.durationSeconds))
                .foregroundStyle(FitlogPalette.titanium)
        }
        guard let score = readinessScore else { return base }
        return base
            + Text("  ·  READINESS ").foregroundStyle(FitlogPalette.titanium)
            + Text("\(score)").foregroundStyle(ShareCardCopy.emerald)
    }

    private var metallicText: LinearGradient {
        LinearGradient(
            colors: [
                Color(white: 0.98),
                Color(white: 0.78),
                Color(white: 0.94),
                Color(white: 0.62)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    @ViewBuilder
    private var heroStats: some View {
        HStack(alignment: .top, spacing: CarbideSpacing.xs) {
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
                Text("EXERCISES")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.1)
                    .foregroundStyle(FitlogPalette.steel)
                ForEach(rows) { row in
                    exerciseRow(row)
                }
                let hidden = summary.exerciseBreakdown.count - rows.count
                if hidden > 0 {
                    Text("+ \(hidden) more")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(FitlogPalette.steel.opacity(0.85))
                }
            }
        }
    }

    private func exerciseRow(_ row: WorkoutCompletionExerciseLine) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(row.exerciseName)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(FitlogPalette.titanium)
                .lineLimit(1)
            Spacer(minLength: 6)
            if row.newPRSetCount > 0 {
                Text("PR")
                    .font(.system(size: 9, weight: .bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(ShareCardCopy.amber))
                    .foregroundStyle(FitlogPalette.obsidian)
                    .accessibilityLabel("Personal record")
            }
            Text(exerciseDetail(row))
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(FitlogPalette.titanium.opacity(0.88))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, CarbideSpacing.xs)
        .padding(.vertical, 5)
        .background(ShareCardCopy.card, in: RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous)
                .strokeBorder(FitlogPalette.hairline, lineWidth: 1)
        )
    }

    private var footer: some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                Image("CarbideMark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: format == .square1x1 ? 22 : 28, height: format == .square1x1 ? 22 : 28)
                    .accessibilityHidden(true)
                Text(ShareCardCopy.footerBrand)
                    .font(.system(size: format == .square1x1 ? 14 : 16, weight: .semibold))
                    .tracking(2.4)
                    .foregroundStyle(FitlogPalette.titanium)
                    .lineLimit(1)
            }
            VStack(spacing: 1) {
                Text(ShareCardCopy.footerStoreLine)
                    .font(.system(size: ShareCardCopy.minimumFooterPointSize, weight: .semibold))
                    .foregroundStyle(ShareCardCopy.ice)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(ShareCardCopy.footerSearchLine)
                    .font(.system(size: ShareCardCopy.minimumFooterPointSize, weight: .medium))
                    .foregroundStyle(FitlogPalette.steel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if ShareCardCopy.showsPrintedAppStoreURL(for: format) {
                    Text(ShareCardCopy.footerAppStoreURLLine)
                        .font(.system(size: ShareCardCopy.minimumFooterPointSize, weight: .medium))
                        .foregroundStyle(FitlogPalette.steel)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                if format == .story9x16, showQRCode, let qrImage = storyQRImage {
                    Image(uiImage: qrImage)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: CarbideHitTarget.minimum, height: CarbideHitTarget.minimum)
                        .accessibilityHidden(true)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(footerAccessibilityLabel)
    }

    private var footerAccessibilityLabel: String {
        var parts = [AppBrand.name, ShareCardCopy.footerStoreLine, ShareCardCopy.footerSearchLine]
        if ShareCardCopy.showsPrintedAppStoreURL(for: format) {
            parts.append(ShareCardCopy.footerAppStoreURLLine)
        }
        return parts.joined(separator: ". ")
    }

    #if canImport(UIKit)
    private var storyQRImage: UIImage? {
        ShareCardQRCode.makeImage(
            for: AppBrand.appStoreCampaignURL(campaign: AppBrand.imageShareCampaign)
        )
    }
    #endif

    @ViewBuilder
    private var background: some View {
        if showsOpaqueBackground {
            ZStack {
                ShareCardCopy.canvas
                CarbideHexGrid()
                    .opacity(0.9)
            }
        } else {
            Color.clear
        }
    }

    @ViewBuilder
    private var frameOverlay: some View {
        if showsOpaqueBackground {
            Rectangle()
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color(white: 0.78),
                            Color(white: 0.38),
                            Color(white: 0.68),
                            Color(white: 0.32)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 3
                )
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
            if let score = readinessScore {
                items.append(StatItem(title: "Readiness", value: "\(score)"))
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
        if let score = readinessScore {
            items.append(StatItem(title: "Readiness", value: "\(score)"))
        }
        return items
    }

    private func statPill(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased())
                .font(.system(size: 9, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(FitlogPalette.steel)
                .lineLimit(1)
            Text(value)
                .font(.system(size: statValueSize, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(title == "Readiness" ? ShareCardCopy.emerald : FitlogPalette.titanium)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(.horizontal, CarbideSpacing.xs)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ShareCardCopy.card, in: RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous)
                .strokeBorder(FitlogPalette.hairline, lineWidth: 1)
        )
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
        case .story9x16: return 40
        case .portrait4x5: return 32
        case .square1x1: return 24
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
        let caption = summary.shareCaption(displayUnit: displayUnit, includeReadiness: includeReadiness)
        switch resolvedVariant {
        case .summary:
            return "\(summary.workoutName). \(caption)"
        case .prCelebration:
            return "New personal record. \(caption)"
        case .milestone:
            let milestone = summary.shareMilestone
            let headline = milestone.map { "\($0.value) \($0.label)" } ?? summary.workoutName
            return "\(headline). \(caption)"
        }
    }
}

private struct CarbideHexGrid: View {
    var body: some View {
        Canvas { context, size in
            let radius: CGFloat = 16
            let hexWidth = radius * sqrt(3)
            let rowHeight = radius * 1.5
            let rows = Int(size.height / rowHeight) + 2
            let cols = Int(size.width / hexWidth) + 2
            for row in 0..<rows {
                for col in 0..<cols {
                    let xOffset = row.isMultiple(of: 2) ? 0 : hexWidth / 2
                    let center = CGPoint(
                        x: CGFloat(col) * hexWidth + xOffset,
                        y: CGFloat(row) * rowHeight
                    )
                    var path = Path()
                    for index in 0..<6 {
                        let angle = (CGFloat(index) * .pi / 3) - (.pi / 6)
                        let point = CGPoint(
                            x: center.x + radius * cos(angle),
                            y: center.y + radius * sin(angle)
                        )
                        if index == 0 {
                            path.move(to: point)
                        } else {
                            path.addLine(to: point)
                        }
                    }
                    path.closeSubpath()
                    context.stroke(path, with: .color(Color.white.opacity(0.045)), lineWidth: 0.7)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
        displayUnit: .pounds,
        variant: .prCelebration,
        format: .story9x16,
        includeReadiness: true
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
        workoutName: "Upper Push",
        durationSeconds: 52 * 60,
        totalSets: 12,
        totalVolumePounds: 14_820,
        exercisesWithSets: 4,
        totalResolvedExercises: 4,
        personalRecordCount: 1,
        exerciseBreakdown: sampleExercises(prOnFirst: true),
        personalRecordHighlights: ["Barbell Bench Press — New weight PR"],
        totalCardioDurationSeconds: 0,
        totalCardioDistanceMeters: 0,
        cardioSegmentCount: 0,
        completedAt: Date(timeIntervalSince1970: 1_766_000_000),
        dayStreak: 30,
        weekStreak: 8,
        readinessScore: 88,
        prHero: ShareCardPRHero(
            exerciseName: "Barbell Bench Press",
            weightPounds: 245,
            reps: 5,
            fallbackDetail: "Barbell Bench Press — New weight PR"
        )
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
                exerciseName: "Barbell Bench Press",
                workingSetCount: 3,
                volumePounds: 3525,
                newPRSetCount: prOnFirst ? 1 : 0
            ),
            WorkoutCompletionExerciseLine(
                exerciseName: "Back Squat",
                workingSetCount: 4,
                volumePounds: 3200,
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

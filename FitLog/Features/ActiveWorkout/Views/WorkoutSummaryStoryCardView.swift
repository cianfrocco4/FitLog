//
//  WorkoutSummaryStoryCardView.swift
//  FitLog
//
//  9:16 Carbide story card for a finished workout. Dark and Light themes
//  keep text contrast at 4.5:1 using FitlogPalette roles.
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct WorkoutSummaryStoryCardView: View {
    let model: WorkoutSummaryStoryCardModel
    let template: WorkoutSummaryStoryTemplate
    let theme: WorkoutSummaryStoryTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            titleBlock
                .padding(.top, CarbideSpacing.md)
            switch template {
            case .totals:
                totalsContent
                    .padding(.top, CarbideSpacing.lg)
            case .exerciseList:
                exerciseListContent
                    .padding(.top, CarbideSpacing.md)
            }
            Spacer(minLength: CarbideSpacing.sm)
            footer
                .layoutPriority(1)
        }
        .padding(ShareCardFormat.story9x16.contentInsets)
        .frame(
            width: WorkoutSummaryStoryCardModel.exportPointSize.width,
            height: WorkoutSummaryStoryCardModel.exportPointSize.height,
            alignment: .topLeading
        )
        .background(background)
        .overlay { frameOverlay }
        .clipped()
        .environment(\.colorScheme, theme.colorScheme)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier(FitLogA11yID.storyShareCard)
        .accessibilityLabel(accessibilitySummary)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: CarbideSpacing.xs) {
            Text(AppBrand.wordmark)
                .font(.caption.weight(.semibold))
                .tracking(1.6)
                .foregroundStyle(FitlogPalette.primaryText)
            Spacer(minLength: CarbideSpacing.xs)
            if let dateLine = model.dateLine {
                Text(dateLine)
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .lineLimit(1)
            }
        }
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            Text(model.workoutName)
                .font(.title.weight(.bold))
                .foregroundStyle(FitlogPalette.primaryText)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            Text(model.durationLine)
                .font(CarbideTypography.tabularNumericPill)
                .monospacedDigit()
                .foregroundStyle(FitlogPalette.secondaryText)
                .lineLimit(1)
        }
    }

    private var totalsContent: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.sm) {
            metricTile(title: model.volumeTitle, value: model.volumeLine, emphasized: true)
            HStack(alignment: .top, spacing: CarbideSpacing.xs) {
                metricTile(title: "Duration", value: model.durationLine, emphasized: false)
                metricTile(title: "Sets", value: model.setsLine, emphasized: false)
            }
            if let prCountLine = model.prCountLine {
                prBlock(countLine: prCountLine)
            }
        }
    }

    private func prBlock(countLine: String) -> some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            Text(countLine.uppercased())
                .font(.caption.weight(.bold))
                .tracking(0.8)
                .foregroundStyle(FitlogPalette.caution)
            ForEach(Array(model.prHighlights.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .carbideBody()
                    .foregroundStyle(FitlogPalette.primaryText)
                    .lineLimit(2)
            }
            if let more = model.morePRsLine {
                Text(more)
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.secondaryText)
            }
        }
        .padding(CarbideSpacing.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            FitlogPalette.card,
            in: RoundedRectangle(cornerRadius: CarbideRadius.cardCompact, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: CarbideRadius.cardCompact, style: .continuous)
                .strokeBorder(FitlogPalette.cardBorder, lineWidth: CarbideSpacing.hairlineDividerHeight)
        )
    }

    private var exerciseListContent: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            HStack(spacing: CarbideSpacing.xs) {
                Text(model.setsLine)
                    .font(CarbideTypography.tabularNumericPill)
                    .monospacedDigit()
                    .foregroundStyle(FitlogPalette.primaryText)
                Text("·")
                    .foregroundStyle(FitlogPalette.secondaryText)
                Text(model.volumeLine)
                    .font(CarbideTypography.tabularNumericPill)
                    .monospacedDigit()
                    .foregroundStyle(FitlogPalette.primaryText)
                    .lineLimit(1)
            }
            ForEach(model.exerciseRows) { row in
                exerciseRow(row)
            }
            if let more = model.moreExercisesLine {
                Text(more)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .padding(.top, CarbideSpacing.xxs)
            }
        }
    }

    private func exerciseRow(_ row: WorkoutSummaryStoryExerciseRow) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: CarbideSpacing.xs) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FitlogPalette.primaryText)
                    .lineLimit(1)
                Text(row.topSetSummary)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: CarbideSpacing.xs)
            if row.isPersonalRecord {
                Text("PR")
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, CarbideSpacing.xs)
                    .padding(.vertical, CarbideSpacing.xxs)
                    .background(Capsule().fill(FitlogPalette.caution))
                    .foregroundStyle(FitlogPalette.onBrightFill)
            }
            Text(row.setCountLabel)
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(FitlogPalette.primaryText)
                .lineLimit(1)
        }
        .padding(.horizontal, CarbideSpacing.sm)
        .padding(.vertical, CarbideSpacing.xs)
        .background(
            FitlogPalette.card,
            in: RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: CarbideRadius.badge, style: .continuous)
                .strokeBorder(FitlogPalette.cardBorder, lineWidth: CarbideSpacing.hairlineDividerHeight)
        )
    }

    private func metricTile(title: String, value: String, emphasized: Bool) -> some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .tracking(0.6)
                .foregroundStyle(FitlogPalette.secondaryText)
                .lineLimit(1)
            Text(value)
                .font(emphasized ? CarbideTypography.heroMetric : CarbideTypography.tabularNumericPill)
                .monospacedDigit()
                .foregroundStyle(FitlogPalette.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(CarbideSpacing.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            FitlogPalette.card,
            in: RoundedRectangle(cornerRadius: CarbideRadius.cardCompact, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: CarbideRadius.cardCompact, style: .continuous)
                .strokeBorder(FitlogPalette.cardBorder, lineWidth: CarbideSpacing.hairlineDividerHeight)
        )
    }

    private var footer: some View {
        HStack(spacing: CarbideSpacing.xs) {
            Image("CarbideMark")
                .resizable()
                .scaledToFit()
                .frame(width: CarbideSpacing.xl, height: CarbideSpacing.xl)
                .accessibilityHidden(true)
            Text(model.footerBrand)
                .font(.subheadline.weight(.semibold))
                .tracking(2.2)
                .foregroundStyle(FitlogPalette.primaryText)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(AppBrand.name)
    }

    private var background: some View {
        ZStack {
            FitlogPalette.canvas
            WorkoutSummaryStoryHexGrid(theme: theme)
                .opacity(0.9)
        }
    }

    private var frameOverlay: some View {
        Rectangle()
            .strokeBorder(FitlogPalette.cardBorder, lineWidth: 3)
    }

    private var accessibilitySummary: String {
        var parts = [
            template.accessibilityName,
            model.workoutName,
            model.durationLine,
            model.volumeTitle,
            model.volumeLine,
            model.setsLine
        ]
        if let pr = model.prCountLine {
            parts.append(pr)
        }
        if let more = model.moreExercisesLine {
            parts.append(more)
        }
        parts.append(AppBrand.name)
        return parts.joined(separator: ". ")
    }
}

private struct WorkoutSummaryStoryHexGrid: View {
    let theme: WorkoutSummaryStoryTheme

    var body: some View {
        Canvas { context, size in
            let radius: CGFloat = 16
            let hexWidth = radius * sqrt(3)
            let rowHeight = radius * 1.5
            let rows = Int(size.height / rowHeight) + 2
            let cols = Int(size.width / hexWidth) + 2
            let stroke = theme == .dark
                ? FitlogPalette.titanium.opacity(0.045)
                : FitlogPalette.obsidian.opacity(0.06)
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
                    context.stroke(path, with: .color(stroke), lineWidth: 0.7)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

#if canImport(UIKit)
enum WorkoutSummaryStoryCardRenderer {
    @MainActor
    static func image(
        model: WorkoutSummaryStoryCardModel,
        template: WorkoutSummaryStoryTemplate,
        theme: WorkoutSummaryStoryTheme
    ) -> UIImage? {
        let card = WorkoutSummaryStoryCardView(model: model, template: template, theme: theme)
        let renderer = ImageRenderer(content: card)
        renderer.scale = ShareCardFormat.exportScale
        renderer.proposedSize = ProposedViewSize(
            width: WorkoutSummaryStoryCardModel.exportPointSize.width,
            height: WorkoutSummaryStoryCardModel.exportPointSize.height
        )
        renderer.isOpaque = true
        return renderer.uiImage
    }
}
#endif

#Preview("Totals · Dark") {
    WorkoutSummaryStoryCardView(
        model: .make(from: WorkoutShareCardPreviewData.withPRs, unit: .pounds),
        template: .totals,
        theme: .dark
    )
}

#Preview("Exercises · Light") {
    WorkoutSummaryStoryCardView(
        model: .make(from: WorkoutShareCardPreviewData.strength, unit: .kilograms),
        template: .exerciseList,
        theme: .light
    )
}

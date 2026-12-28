//
//  LastSessionExerciseReviewCard.swift
//  FitLog
//
//  Last-time review for the focused exercise. The logger shows one compact
//  tappable line; the half-sheet keeps the full last-session detail.
//

import SwiftUI

enum LastSessionExerciseReviewCardStyle {
    case compact
    case detail
}

struct LastSessionExerciseReviewCard: View {
    let performance: PriorWorkoutPerformance
    let unit: WeightDisplayUnit
    /// Variant, swap, and shared setup. Off once this session has logged sets.
    let showsSetup: Bool
    var style: LastSessionExerciseReviewCardStyle = .detail
    var onSelectSet: ((LoggedSet) -> Void)? = nil
    var onOpenDetails: (() -> Void)? = nil

    private var compactPresentation: LastSessionExerciseReviewPresentation {
        let topSet = performance.sets.first
        let summary: String? = {
            guard let topSet else { return nil }
            return topSet.isCardioEntry
                ? topSet.cardioDisplaySummary
                : topSet.weightRepsDisplaySummary(displayUnit: unit)
        }()
        return LastSessionExerciseReviewPresentation.make(
            relativeTitle: PriorWorkoutPerformance.relativeTitle(for: performance.performedAt),
            setCount: performance.sets.count,
            topSetSummary: summary
        )
    }

    var body: some View {
        switch style {
        case .compact:
            compactBody
        case .detail:
            detailBody
        }
    }

    @ViewBuilder
    private var compactBody: some View {
        if let line = compactPresentation.compactLine {
            Button {
                onOpenDetails?()
            } label: {
                HStack(spacing: CarbideSpacing.xs) {
                    Text(line)
                        .carbideCaption()
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .lineLimit(1)
                    Spacer(minLength: CarbideSpacing.xs)
                    Image(systemName: "chevron.right")
                        .carbideCaption()
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .accessibilityHidden(true)
                }
                .carbideTapTarget()
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(line)
            .accessibilityHint("Opens last session details")
            .accessibilityAddTraits(.isButton)
        }
    }

    private var detailBody: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            Text(PriorWorkoutPerformance.relativeTitle(for: performance.performedAt))
                .carbideRowTitle()
                .foregroundStyle(FitlogPalette.primaryText)

            if showsSetup {
                if performance.wasSwapped {
                    Text("Swapped \(performance.plannedName ?? "the planned exercise") for \(performance.performedName)")
                        .carbideCaption()
                        .foregroundStyle(FitlogPalette.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(performance.performedName)
                        .carbideCaption()
                        .foregroundStyle(FitlogPalette.secondaryText)
                }
                if let setup = performance.sharedSetupSummary {
                    Text("Setup · \(setup)")
                        .carbideCaption()
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            ForEach(Array(performance.sets.enumerated()), id: \.element.id) { index, set in
                setLine(index: index, set: set)
            }
        }
        .padding(CarbideSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .carbideCardChrome(cornerRadius: CarbideRadius.cardCompact)
    }

    @ViewBuilder
    private func setLine(index: Int, set: LoggedSet) -> some View {
        let summary = set.isCardioEntry
            ? set.cardioDisplaySummary
            : set.weightRepsDisplaySummary(displayUnit: unit)
        let config = set.configurationSummary(fieldNames: performance.configurationFields)
        let showsConfig = showsSetup && performance.sharedSetupSummary == nil && !config.isEmpty

        let content = VStack(alignment: .leading, spacing: CarbideSpacing.xxs) {
            HStack(alignment: .firstTextBaseline, spacing: CarbideSpacing.xs) {
                Text("Set \(index + 1)")
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.secondaryText)
                if let badge = set.setTypeBadgeLabel {
                    Text(badge)
                        .carbideCaption()
                        .padding(.horizontal, CarbideSpacing.xs)
                        .padding(.vertical, CarbideSpacing.xxs)
                        .background(FitlogPalette.accent.opacity(LastSessionSetTypeBadgeContrast.tintOpacity))
                        .foregroundStyle(FitlogPalette.primaryText)
                        .clipShape(Capsule())
                }
                Spacer(minLength: CarbideSpacing.xs)
                Text(summary)
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.primaryText)
            }
            if showsSetup {
                Text("Rest \(set.restTime)s")
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.secondaryText)
            }
            if showsConfig {
                Text(config)
                    .carbideCaption()
                    .foregroundStyle(FitlogPalette.secondaryText)
            }
        }

        if let onSelectSet, !set.isCardioEntry {
            Button {
                onSelectSet(set)
            } label: {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Last time set \(index + 1), \(summary)")
            .accessibilityHint("Fills the next set with this weight and reps")
        } else {
            content
                .accessibilityElement(children: .combine)
                .accessibilityLabel(lineLabel(index: index, set: set, summary: summary))
        }
    }

    private func lineLabel(index: Int, set: LoggedSet, summary: String) -> String {
        var parts = ["Set \(index + 1)"]
        if let badge = set.setTypeBadgeLabel {
            parts.append(badge)
        }
        parts.append(summary)
        return parts.joined(separator: ", ")
    }
}

struct LastSessionExerciseReviewSheet: View {
    let performance: PriorWorkoutPerformance
    let unit: WeightDisplayUnit
    let showsSetup: Bool
    var onSelectSet: ((LoggedSet) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                LastSessionExerciseReviewCard(
                    performance: performance,
                    unit: unit,
                    showsSetup: showsSetup,
                    style: .detail,
                    onSelectSet: onSelectSet
                )
                .padding(CarbideSpacing.screenHorizontalMargin)
            }
            .background(FitlogPalette.canvas)
            .navigationTitle("Last time")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Done")
                            .carbideTapTarget()
                    }
                    .carbideToolbarTextButton()
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

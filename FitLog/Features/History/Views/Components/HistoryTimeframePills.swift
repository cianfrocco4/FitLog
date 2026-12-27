//
//  HistoryTimeframePills.swift
//  FitLog
//
//  Robinhood-style Overview timeframe pills: 30D free; 3M, 1Y, All Premium.
//

import SwiftUI

struct HistoryTimeframePills: View {
    let selected: HistoryDayRange
    let isPremium: Bool
    let onTap: (HistoryDayRange) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: CarbideSpacing.xs) {
                ForEach(HistoryOverviewPresentation.pillRanges) { range in
                    pill(for: range)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("History timeframe")
    }

    private func pill(for range: HistoryDayRange) -> some View {
        let isSelected = selected == range
        let isLocked = range.requiresPremium && !isPremium

        return Button {
            onTap(range)
        } label: {
            HStack(spacing: CarbideSpacing.xxs) {
                Text(range.pillLabel)
                    .font(.subheadline.weight(isSelected ? .semibold : .medium))
                    .monospacedDigit()
                if isLocked {
                    Image(systemName: "lock.fill")
                        .font(.caption2)
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(isSelected ? FitlogPalette.onBrightFill : FitlogPalette.secondaryText)
            .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
            .padding(.vertical, CarbideSpacing.pillVerticalPadding)
            .carbideTapTarget()
            .background(
                Capsule(style: .continuous)
                    .fill(isSelected ? FitlogPalette.accent : FitlogPalette.subtleFill)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(isSelected ? Color.clear : FitlogPalette.cardBorder, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: selected)
        .accessibilityLabel(HistoryOverviewPresentation.pillAccessibilityLabel(for: range, isPremium: isPremium))
        .accessibilityHint(HistoryOverviewPresentation.pillAccessibilityHint(for: range, isPremium: isPremium))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(HistoryOverviewPresentation.pillAccessibilityIdentifier(for: range))
        .sensoryFeedback(.selection, trigger: selected)
    }
}

#Preview("Free · 30D") {
    HistoryTimeframePills(selected: .d30, isPremium: false, onTap: { _ in })
        .padding()
        .background(FitlogPalette.canvas)
        .preferredColorScheme(.dark)
}

#Preview("Premium · 1Y light") {
    HistoryTimeframePills(selected: .y1, isPremium: true, onTap: { _ in })
        .padding()
        .background(FitlogPalette.canvas)
        .preferredColorScheme(.light)
}

#Preview("Free · Dynamic Type") {
    HistoryTimeframePills(selected: .d30, isPremium: false, onTap: { _ in })
        .padding()
        .background(FitlogPalette.canvas)
        .environment(\.dynamicTypeSize, .accessibility2)
        .preferredColorScheme(.dark)
}

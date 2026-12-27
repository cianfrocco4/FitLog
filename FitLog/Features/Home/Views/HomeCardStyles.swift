//
//  HomeCardStyles.swift
//  FitLog
//
//  Tiered card surfaces for the Home dashboard visual hierarchy.
//

import SwiftUI

enum HomeCardTier {
    case primary
    case secondary
    case tertiary
}

private struct HomeCardTierModifier: ViewModifier {
    let tier: HomeCardTier

    func body(content: Content) -> some View {
        content
            .padding(CarbideSpacing.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(background)
            .overlay(overlay)
            .clipShape(RoundedRectangle(cornerRadius: CarbideRadius.card, style: .continuous))
    }

    @ViewBuilder
    private var background: some View {
        switch tier {
        case .primary:
            RoundedRectangle(cornerRadius: CarbideRadius.card, style: .continuous)
                .fill(FitlogPalette.card)
        case .secondary:
            RoundedRectangle(cornerRadius: CarbideRadius.card, style: .continuous)
                .fill(FitlogPalette.card)
        case .tertiary:
            RoundedRectangle(cornerRadius: CarbideRadius.card, style: .continuous)
                .fill(FitlogPalette.subtleFill.opacity(0.55))
        }
    }

    @ViewBuilder
    private var overlay: some View {
        switch tier {
        case .primary:
            RoundedRectangle(cornerRadius: CarbideRadius.card, style: .continuous)
                .strokeBorder(FitlogPalette.ice.opacity(0.55), lineWidth: 1)
        case .secondary:
            RoundedRectangle(cornerRadius: CarbideRadius.card, style: .continuous)
                .strokeBorder(FitlogPalette.cardBorder, lineWidth: 1)
        case .tertiary:
            EmptyView()
        }
    }
}

extension View {
    func homeCardTier(_ tier: HomeCardTier) -> some View {
        modifier(HomeCardTierModifier(tier: tier))
    }
}

extension WorkoutKind {
    var homeSystemImage: String {
        switch self {
        case .strength: return "dumbbell.fill"
        case .cardio: return "figure.run"
        case .hybrid: return "figure.strengthtraining.functional"
        }
    }

    var homeAccentColor: Color {
        switch self {
        case .strength: return FitlogPalette.chartPrimary
        case .cardio: return FitlogPalette.chartSecondary
        case .hybrid: return FitlogPalette.highlight
        }
    }
}

enum HomeWorkoutFormatting {
    static func estimatedDurationMinutes(exerciseCount: Int) -> Int {
        guard exerciseCount > 0 else { return 0 }
        return max(15, exerciseCount * 8)
    }

    static func lastDoneLabel(for date: Date?, reference: Date = Date(), calendar: Calendar = .current) -> String {
        guard let date else { return "Never started" }
        let start = calendar.startOfDay(for: date)
        let ref = calendar.startOfDay(for: reference)
        let days = calendar.dateComponents([.day], from: start, to: ref).day ?? 0
        switch days {
        case 0: return "Last done today"
        case 1: return "Last done yesterday"
        default: return "Last done \(days)d ago"
        }
    }
}

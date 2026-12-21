//
//  OnboardingHairlineRow.swift
//  FitLog
//
//  Compact Robinhood-style row: icon, title, muted detail, optional chevron.
//

import SwiftUI

struct OnboardingHairlineRow: View {
    let title: String
    let detail: String
    let systemImage: String
    var recommended: Bool = false
    var showsChevron: Bool = false

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(FitlogPalette.accent)
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(FitlogPalette.primaryText)
                    if recommended {
                        Text("Recommended")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(FitlogPalette.highlight)
                    }
                }
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}

#Preview("Benefit row") {
    OnboardingHairlineRow(
        title: OnboardingCopy.benefitPlanTitle,
        detail: OnboardingCopy.benefitPlanDetail,
        systemImage: "calendar"
    )
    .padding(.horizontal)
    .carbideScreen()
}

#Preview("Choice row dark") {
    OnboardingHairlineRow(
        title: OnboardingCopy.planWeekTitle,
        detail: OnboardingCopy.planWeekDetail,
        systemImage: "calendar.badge.clock",
        recommended: true,
        showsChevron: true
    )
    .padding(.horizontal)
    .carbideScreen()
    .preferredColorScheme(.dark)
}

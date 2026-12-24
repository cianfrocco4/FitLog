//
//  OnboardingStartChoiceView.swift
//  FitLog
//
//  Two compact first-run paths plus a quiet explore option.
//

import SwiftUI

struct OnboardingStartChoiceView: View {
    var onPlanWeek: () -> Void
    var onLogWorkout: () -> Void
    var onSwitchingApps: () -> Void
    var onExplore: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(OnboardingCopy.startChoiceTitle)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(FitlogPalette.primaryText)
                    .accessibilityAddTraits(.isHeader)

                Text(OnboardingCopy.startChoiceDetail)
                    .font(.subheadline)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .padding(.top, 6)
                    .padding(.bottom, 12)

                Button(action: onPlanWeek) {
                    OnboardingHairlineRow(
                        title: OnboardingCopy.planWeekTitle,
                        detail: OnboardingCopy.planWeekDetail,
                        systemImage: "calendar.badge.clock",
                        recommended: true,
                        showsChevron: true
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("onboarding.planWeek")
                .accessibilityLabel(OnboardingCopy.planWeekTitle)
                .accessibilityHint(OnboardingCopy.planWeekDetail)
                .accessibilityAddTraits(.isButton)

                hairline

                Button(action: onLogWorkout) {
                    OnboardingHairlineRow(
                        title: OnboardingCopy.logWorkoutTitle,
                        detail: OnboardingCopy.logWorkoutDetail,
                        systemImage: "dumbbell.fill",
                        showsChevron: true
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("onboarding.logWorkout")
                .accessibilityLabel(OnboardingCopy.logWorkoutTitle)
                .accessibilityHint(OnboardingCopy.logWorkoutDetail)
                .accessibilityAddTraits(.isButton)

                hairline

                Button(action: onSwitchingApps) {
                    OnboardingHairlineRow(
                        title: OnboardingCopy.switchingAppsTitle,
                        detail: OnboardingCopy.switchingAppsDetail,
                        systemImage: "square.and.arrow.down",
                        showsChevron: true
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(FitLogA11yID.onboardingSwitchingApps)
                .accessibilityLabel(OnboardingCopy.switchingAppsTitle)
                .accessibilityHint(OnboardingCopy.switchingAppsHint)
                .accessibilityAddTraits(.isButton)

                Button(OnboardingCopy.exploreTitle, action: onExplore)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 28)
                    .padding(.vertical, 12)
                    .accessibilityIdentifier("onboarding.explore")
                    .accessibilityLabel(OnboardingCopy.exploreTitle)
                    .accessibilityHint("Opens Home with tips on creating a workout or program")
                    .accessibilityAddTraits(.isButton)
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var hairline: some View {
        Rectangle()
            .fill(FitlogPalette.cardBorder)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

#Preview("Start choice") {
    OnboardingStartChoiceView(onPlanWeek: {}, onLogWorkout: {}, onSwitchingApps: {}, onExplore: {})
        .carbideScreen()
}

#Preview("Start choice dark") {
    OnboardingStartChoiceView(onPlanWeek: {}, onLogWorkout: {}, onSwitchingApps: {}, onExplore: {})
        .carbideScreen()
        .preferredColorScheme(.dark)
}

#Preview("Start choice accessibility") {
    OnboardingStartChoiceView(onPlanWeek: {}, onLogWorkout: {}, onSwitchingApps: {}, onExplore: {})
        .carbideScreen()
        .environment(\.dynamicTypeSize, .accessibility2)
}

#Preview("Start choice compact") {
    OnboardingStartChoiceView(onPlanWeek: {}, onLogWorkout: {}, onSwitchingApps: {}, onExplore: {})
        .carbideScreen()
        .previewDevice("iPhone SE (3rd generation)")
}

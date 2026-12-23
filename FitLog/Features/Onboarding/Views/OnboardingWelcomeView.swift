//
//  OnboardingWelcomeView.swift
//  FitLog
//
//  Single value-first welcome: headline, three benefit rows, one CTA.
//

import SwiftUI

struct OnboardingWelcomeView: View {
    var onGetStarted: () -> Void
    @State private var didTapGetStarted = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                CarbideWordmark(markSize: 36, titleSize: 16)
                    .padding(.bottom, 28)

                Text(OnboardingCopy.welcomeHeadline)
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(FitlogPalette.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)

                VStack(spacing: 0) {
                    OnboardingHairlineRow(
                        title: OnboardingCopy.benefitPlanTitle,
                        detail: OnboardingCopy.benefitPlanDetail,
                        systemImage: "calendar"
                    )
                    hairline
                    OnboardingHairlineRow(
                        title: OnboardingCopy.benefitLogTitle,
                        detail: OnboardingCopy.benefitLogDetail,
                        systemImage: "dumbbell.fill"
                    )
                    hairline
                    OnboardingHairlineRow(
                        title: OnboardingCopy.benefitAdjustTitle,
                        detail: OnboardingCopy.benefitAdjustDetail,
                        systemImage: "slider.horizontal.3"
                    )
                }
                .padding(.top, 28)

                if let footer = OfflineFirstConfidencePresentation.copy(for: .onboardingWelcome) {
                    Text(footer)
                        .font(.caption)
                        .foregroundStyle(FitlogPalette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 20)
                        .accessibilityLabel(footer)
                        .accessibilityHint("Carbide works offline for logging, History, and Plan, with no account required to log workouts")
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                didTapGetStarted = true
                onGetStarted()
            } label: {
                Text(OnboardingCopy.getStarted)
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.carbideProminent)
            .accessibilityIdentifier("onboarding.next")
            .accessibilityLabel(OnboardingCopy.getStarted)
            .accessibilityHint("Continues to choose how you want to start")
            .accessibilityAddTraits(.isButton)
            .sensoryFeedback(.impact(flexibility: .solid, intensity: 0.6), trigger: didTapGetStarted)
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 16)
            .background(FitlogPalette.canvas)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding.welcome")
    }

    private var hairline: some View {
        Rectangle()
            .fill(FitlogPalette.cardBorder)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

#Preview("Welcome light") {
    OnboardingWelcomeView(onGetStarted: {})
        .carbideScreen()
}

#Preview("Welcome dark") {
    OnboardingWelcomeView(onGetStarted: {})
        .carbideScreen()
        .preferredColorScheme(.dark)
}

#Preview("Welcome accessibility") {
    OnboardingWelcomeView(onGetStarted: {})
        .carbideScreen()
        .environment(\.dynamicTypeSize, .accessibility2)
}

#Preview("Welcome compact") {
    OnboardingWelcomeView(onGetStarted: {})
        .carbideScreen()
        .previewDevice("iPhone SE (3rd generation)")
}

#Preview("Welcome landscape") {
    OnboardingWelcomeView(onGetStarted: {})
        .carbideScreen()
        .previewInterfaceOrientation(.landscapeLeft)
}

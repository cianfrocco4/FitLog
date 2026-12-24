//
//  OnboardingAchesView.swift
//  FitLog
//
//  Optional 1-tap nagging-aches chips. Skip saves nothing. Side defaults to Both.
//

import SwiftUI

struct OnboardingAchesView: View {
    @Binding var drafts: [OnboardingAcheDraft]
    var onSelectionChanged: (() -> Void)? = nil
    var onSkip: () -> Void
    var onContinue: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(OnboardingCopy.achesTitle)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(FitlogPalette.primaryText)
                    .accessibilityAddTraits(.isHeader)

                Text(OnboardingCopy.achesDetail)
                    .font(.subheadline)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
                    .padding(.bottom, 16)

                LimitationChipGrid(
                    items: OnboardingAchesLimitationFactory.selectableRegions,
                    title: \.displayTitle,
                    isSelected: { region in drafts.contains(where: { $0.region == region }) },
                    accessibilityHintText: OnboardingCopy.achesRegionHint,
                    onSelect: { region in
                        drafts = OnboardingAchesLimitationFactory.toggling(region: region, in: drafts)
                        onSelectionChanged?()
                    }
                )

                if !drafts.isEmpty {
                    hairline
                        .padding(.vertical, 16)

                    ForEach(drafts) { draft in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(draft.region.displayTitle)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(FitlogPalette.primaryText)
                            LimitationChipGrid(
                                items: LimitationSide.allCases,
                                title: \.displayTitle,
                                isSelected: { $0 == draft.side },
                                accessibilityHintText: OnboardingCopy.achesSideHint,
                                onSelect: { side in
                                    drafts = OnboardingAchesLimitationFactory.settingSide(
                                        side,
                                        for: draft.region,
                                        in: drafts
                                    )
                                    onSelectionChanged?()
                                }
                            )
                        }
                        .padding(.bottom, 12)
                    }
                }

                hairline
                    .padding(.top, 8)

                Text(OnboardingCopy.achesDisclaimer)
                    .font(.caption)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 16)
                    .accessibilityLabel(OnboardingCopy.achesDisclaimer)

                Text(OnboardingCopy.achesClinicianNotice)
                    .font(.caption)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                    .accessibilityLabel(OnboardingCopy.achesClinicianNotice)
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8) {
                Button(action: onContinue) {
                    Text(OnboardingCopy.achesContinue)
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.carbideProminent)
                .accessibilityIdentifier("onboarding.aches.continue")
                .accessibilityLabel(OnboardingCopy.achesContinue)
                .accessibilityHint(OnboardingCopy.achesContinueHint)
                .accessibilityAddTraits(.isButton)

                Button(OnboardingCopy.achesSkip, action: onSkip)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("onboarding.aches.skip")
                    .accessibilityLabel(OnboardingCopy.achesSkip)
                    .accessibilityHint(OnboardingCopy.achesSkipHint)
                    .accessibilityAddTraits(.isButton)
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 16)
            .background(FitlogPalette.canvas)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding.aches")
    }

    private var hairline: some View {
        Rectangle()
            .fill(FitlogPalette.cardBorder)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

#Preview("Aches") {
    OnboardingAchesView(drafts: .constant([]), onSkip: {}, onContinue: {})
        .carbideScreen()
}

#Preview("Aches selected dark") {
    OnboardingAchesView(
        drafts: .constant([OnboardingAcheDraft(region: .shoulder, side: .both)]),
        onSkip: {},
        onContinue: {}
    )
    .carbideScreen()
    .preferredColorScheme(.dark)
}

#Preview("Aches accessibility") {
    OnboardingAchesView(drafts: .constant([]), onSkip: {}, onContinue: {})
        .carbideScreen()
        .environment(\.dynamicTypeSize, .accessibility2)
}

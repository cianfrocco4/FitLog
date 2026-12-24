//
//  OnboardingWeeklyRhythmView.swift
//  FitLog
//
//  Plan-path weekly session target. Completes first-run setup in one tap.
//

import SwiftUI

struct OnboardingWeeklyRhythmView: View {
    @Binding var sessionsPerWeek: Int
    var onSelectionChanged: (() -> Void)? = nil
    var onContinue: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(OnboardingCopy.weeklyRhythmTitle)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(FitlogPalette.primaryText)
                    .accessibilityAddTraits(.isHeader)

                Text(OnboardingCopy.weeklyRhythmDetail)
                    .font(.subheadline)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
                    .padding(.bottom, 20)

                Stepper(value: $sessionsPerWeek, in: 1...7) {
                    Text(sessionLabel)
                        .font(.headline)
                        .foregroundStyle(FitlogPalette.primaryText)
                }
                .onChange(of: sessionsPerWeek) { _, _ in
                    onSelectionChanged?()
                }
                .padding(.vertical, 8)
                .accessibilityLabel("Sessions per week")
                .accessibilityValue(sessionLabel)
                .accessibilityHint("Sets how many training days to aim for each week")

                hairline
                    .padding(.top, 8)
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(action: onContinue) {
                Text("Continue")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.carbideProminent)
            .accessibilityIdentifier("onboarding.continuePlan")
            .accessibilityLabel("Continue")
            .accessibilityHint("Saves your weekly rhythm and opens the program builder")
            .accessibilityAddTraits(.isButton)
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 16)
            .background(FitlogPalette.canvas)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding.frequency")
    }

    private var sessionLabel: String {
        "\(sessionsPerWeek) session\(sessionsPerWeek == 1 ? "" : "s") per week"
    }

    private var hairline: some View {
        Rectangle()
            .fill(FitlogPalette.cardBorder)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

#Preview("Weekly rhythm") {
    OnboardingWeeklyRhythmView(sessionsPerWeek: .constant(3), onContinue: {})
        .carbideScreen()
}

#Preview("Weekly rhythm dark") {
    OnboardingWeeklyRhythmView(sessionsPerWeek: .constant(4), onContinue: {})
        .carbideScreen()
        .preferredColorScheme(.dark)
}

#Preview("Weekly rhythm accessibility") {
    OnboardingWeeklyRhythmView(sessionsPerWeek: .constant(3), onContinue: {})
        .carbideScreen()
        .environment(\.dynamicTypeSize, .accessibility2)
}

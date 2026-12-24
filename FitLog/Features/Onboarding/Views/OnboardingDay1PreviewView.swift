//
//  OnboardingDay1PreviewView.swift
//  FitLog
//
//  Final first-run confirmation: live Day-1 card, Start Now, and Later.
//

import SwiftUI

struct OnboardingDay1PreviewView: View {
    let preview: OnboardingDay1Preview
    var onStartNow: () -> Void
    var onLater: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(OnboardingCopy.day1Title)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(FitlogPalette.primaryText)
                    .accessibilityAddTraits(.isHeader)

                Text(OnboardingCopy.day1Detail)
                    .font(.subheadline)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
                    .padding(.bottom, 20)

                day1Card
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8) {
                Button(action: onStartNow) {
                    Text(OnboardingCopy.day1StartNow)
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.carbideProminent)
                .accessibilityIdentifier("onboarding.day1.startNow")
                .accessibilityLabel(OnboardingCopy.day1StartNow)
                .accessibilityHint(OnboardingCopy.day1StartNowHint)
                .accessibilityAddTraits(.isButton)

                Button(OnboardingCopy.day1Later, action: onLater)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("onboarding.day1.later")
                    .accessibilityLabel(OnboardingCopy.day1Later)
                    .accessibilityHint(OnboardingCopy.day1LaterHint)
                    .accessibilityAddTraits(.isButton)
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 16)
            .background(FitlogPalette.canvas)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding.day1")
    }

    private var day1Card: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(preview.workoutName)
                .font(.title.weight(.bold))
                .foregroundStyle(FitlogPalette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            Text(metadataLine)
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            hairline

            ForEach(preview.exercises) { exercise in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(exercise.name)
                        .font(.body)
                        .foregroundStyle(FitlogPalette.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Text("\(exercise.sets)×\(exercise.reps)")
                        .font(.subheadline)
                        .foregroundStyle(FitlogPalette.secondaryText)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(exercise.name), \(exercise.sets) sets of \(exercise.reps)")
            }

            if let note = preview.limitationNote {
                hairline
                Text(note)
                    .font(.caption)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(note)
            }
        }
        .padding(16)
        .carbideCardChrome()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(cardAccessibilityLabel)
    }

    private var metadataLine: String {
        [preview.exerciseCountLabel, preview.durationSummary]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private var cardAccessibilityLabel: String {
        var parts = [preview.workoutName, metadataLine]
        parts.append(contentsOf: preview.exerciseNames)
        if let note = preview.limitationNote {
            parts.append(note)
        }
        return parts.joined(separator: ". ")
    }

    private var hairline: some View {
        Rectangle()
            .fill(FitlogPalette.cardBorder)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

#Preview("Day-1 preview") {
    OnboardingDay1PreviewView(
        preview: OnboardingDay1PreviewFactory.make(
            path: .planWeek,
            sessionsPerWeek: 3,
            library: StrengthExerciseSeed.allExercises()
        ),
        onStartNow: {},
        onLater: {}
    )
    .carbideScreen()
}

#Preview("Day-1 preview dark") {
    OnboardingDay1PreviewView(
        preview: OnboardingDay1PreviewFactory.make(
            path: .planWeek,
            sessionsPerWeek: 2,
            library: StrengthExerciseSeed.allExercises()
        ),
        onStartNow: {},
        onLater: {}
    )
    .carbideScreen()
    .preferredColorScheme(.dark)
}

#Preview("Day-1 accessibility") {
    OnboardingDay1PreviewView(
        preview: OnboardingDay1PreviewFactory.make(
            path: .logWorkout,
            sessionsPerWeek: 3,
            library: StrengthExerciseSeed.allExercises()
        ),
        onStartNow: {},
        onLater: {}
    )
    .carbideScreen()
    .environment(\.dynamicTypeSize, .accessibility2)
}

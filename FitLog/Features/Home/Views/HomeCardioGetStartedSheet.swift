//
//  HomeCardioGetStartedSheet.swift
//  FitLog
//
//  First-cardio onboarding details, opened from the compact Home row or the
//  single allowed Home promo banner.
//

import SwiftUI

struct HomeCardioGetStartedSheet: View {
    let hasCardioLibrary: Bool
    let isWorkoutInProgress: Bool
    var onPrimary: () -> Void
    var onStartTemplate: (CardioQuickAddTemplate) -> Void
    var onDismissPermanently: () -> Void
    var onDismiss: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: CarbideSpacing.md) {
                    CardioEmptyStateView(
                        title: hasCardioLibrary
                            ? "Log your first cardio session"
                            : "Build your first cardio workout",
                        message: "Use interval or steady-state templates, then track time and distance while you train.",
                        primaryTitle: hasCardioLibrary ? "Start cardio workout" : "Build cardio workout",
                        primaryAccessibilityHint: hasCardioLibrary
                            ? "Starts your saved cardio workout"
                            : "Opens the cardio workout builder",
                        onPrimary: onPrimary,
                        secondaryTitle: nil,
                        onSecondary: nil
                    )

                    if !isWorkoutInProgress {
                        Text("Quick cardio")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .accessibilityAddTraits(.isHeader)

                        ForEach(CardioQuickAddTemplate.all) { template in
                            Button {
                                onStartTemplate(template)
                            } label: {
                                HStack(spacing: CarbideSpacing.sm) {
                                    Image(systemName: template.systemImage)
                                        .carbideRowTitle()
                                        .foregroundStyle(FitlogPalette.chartSecondary)
                                        .frame(width: 22)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(template.name)
                                            .carbideRowTitle()
                                            .foregroundStyle(.primary)
                                        Text(template.subtitle)
                                            .carbideCaption()
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 0)
                                    Image(systemName: "play.fill")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(.vertical, 10)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(template.name), \(template.subtitle)")
                            .accessibilityHint("Starts a cardio session immediately with this template.")
                        }
                    }

                    Button("Don't show again") {
                        onDismissPermanently()
                        onDismiss()
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHint("Hides the cardio get-started prompt on Home")
                }
                .padding(CarbideSpacing.lg)
            }
            .background(FitlogPalette.canvas)
            .navigationTitle("Cardio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDismiss)
                        .carbideToolbarTextButton()
                }
            }
        }
        .accessibilityIdentifier("home.cardio.sheet")
    }
}

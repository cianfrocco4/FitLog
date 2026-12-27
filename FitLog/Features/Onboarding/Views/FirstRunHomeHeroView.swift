//
//  FirstRunHomeHeroView.swift
//  FitLog
//
//  Empty Home for brand-new users: one place to create a workout or a weekly program.
//

import SwiftUI

struct FirstRunHomeHeroView: View {
    var onNewWorkout: () -> Void
    var onFromTemplate: () -> Void
    var onBuildProgram: () -> Void
    var readinessLine: String? = nil
    var readinessAccessibilityLabel: String = "Readiness"
    var readinessAccessibilityHint: String = "Opens readiness details and how your score is calculated"
    var onOpenReadiness: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Create something to train")
                    .font(.title2.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                Text("Log a session, or build a program so Home knows what to train today.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                firstRunReadinessButton
            }

            workoutCard
            programCard
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("firstRun.hero")
        .spotlightAnchor(.firstRunHero)
    }

    @ViewBuilder
    private var firstRunReadinessButton: some View {
        if let readinessLine, let onOpenReadiness {
            Button(action: onOpenReadiness) {
                Text(readinessLine)
                    .font(CarbideTypography.body)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .carbideTapTarget()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(readinessAccessibilityLabel)
            .accessibilityHint(readinessAccessibilityHint)
            .accessibilityIdentifier(FitLogA11yID.homeReadinessHero)
            .accessibilityAddTraits(.isButton)
        }
    }

    private var workoutCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Log a workout")
                    .font(.headline)
                Text("Pick a template or start from scratch, then add exercises.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 10) {
                Button("New workout") { onNewWorkout() }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("firstRun.newWorkout")
                    .accessibilityHint("Opens a form to create a strength or cardio workout")

                Button("From template") { onFromTemplate() }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("firstRun.fromTemplate")
                    .accessibilityHint("Opens quick-start workout templates")
            }
        }
        .padding(.vertical, 4)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(FitlogPalette.hairline)
                .frame(height: 1)
        }
        .accessibilityElement(children: .contain)
    }

    private var programCard: some View {
        Button(action: onBuildProgram) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text("Build a weekly program")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text("Recommended")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(FitlogPalette.highlight)
                    }
                    Text("Choose a split and we’ll schedule your training days.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("firstRun.buildProgram")
        .accessibilityLabel("Build a weekly program")
        .accessibilityHint("Opens the program builder to schedule your week")
        .accessibilityAddTraits(.isButton)
    }
}

#Preview("Light") {
    FirstRunHomeHeroView(
        onNewWorkout: {},
        onFromTemplate: {},
        onBuildProgram: {},
        readinessLine: "Ready to push",
        onOpenReadiness: {}
    )
    .padding()
}

#Preview("Dark") {
    FirstRunHomeHeroView(
        onNewWorkout: {},
        onFromTemplate: {},
        onBuildProgram: {},
        readinessLine: "Moderate",
        onOpenReadiness: {}
    )
    .padding()
    .preferredColorScheme(.dark)
}

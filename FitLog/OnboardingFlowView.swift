//
//  OnboardingFlowView.swift
//  FitLog
//

import SwiftUI

enum PostOnboardingRoutineAction: Equatable {
    case none
    case homeProgramBuilder
    case homeNewWorkout
}

struct OnboardingFlowView: View {
    @Binding var isPresented: Bool
    /// Called when onboarding ends (including Skip). Use to deep-link into program or workout creation.
    var onPostOnboarding: ((PostOnboardingRoutineAction) -> Void)?

    @Environment(DataManager.self) private var dataVM
    @EnvironmentObject private var userPreferences: UserPreferences

    @State private var page = 0
    @State private var sessionsPerWeek = 3
    @State private var telemetry = OnboardingSessionClock()
    @State private var stepCompletedTick = 0
    @State private var selectionTick = 0
    @State private var skipTick = 0

    private enum Page: Int {
        case welcome = 0
        case startChoice = 1
        case weeklyRhythm = 2
    }

    var body: some View {
        NavigationStack {
            Group {
                switch Page(rawValue: page) ?? .welcome {
                case .welcome:
                    OnboardingWelcomeView {
                        AnalyticsService.shared.trackOnboardingStepCompleted(
                            step: OnboardingTelemetryStep.welcome.rawValue
                        )
                        stepCompletedTick += 1
                        withAnimation { page = Page.startChoice.rawValue }
                    }
                case .startChoice:
                    OnboardingStartChoiceView(
                        onPlanWeek: {
                            AnalyticsService.shared.trackOnboardingStepCompleted(
                                step: OnboardingTelemetryStep.planWeek.rawValue
                            )
                            selectionTick += 1
                            withAnimation { page = Page.weeklyRhythm.rawValue }
                        },
                        onLogWorkout: {
                            AnalyticsService.shared.trackOnboardingStepCompleted(
                                step: OnboardingTelemetryStep.logWorkout.rawValue
                            )
                            selectionTick += 1
                            finishWithAction(.homeNewWorkout, path: .logWorkout)
                        },
                        onExplore: {
                            AnalyticsService.shared.trackOnboardingStepCompleted(
                                step: OnboardingTelemetryStep.explore.rawValue
                            )
                            selectionTick += 1
                            finishWithAction(.none, path: .explore)
                        }
                    )
                case .weeklyRhythm:
                    OnboardingWeeklyRhythmView(
                        sessionsPerWeek: $sessionsPerWeek,
                        onSelectionChanged: { selectionTick += 1 }
                    ) {
                        AnalyticsService.shared.trackOnboardingStepCompleted(
                            step: OnboardingTelemetryStep.weeklyRhythm.rawValue
                        )
                        stepCompletedTick += 1
                        finishWithAction(.homeProgramBuilder, path: .planWeek)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .carbideScreen()
            .navigationTitle(page == Page.welcome.rawValue ? "" : "Get started")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Skip") {
                        skipTick += 1
                        finishWithAction(.none, path: .skip)
                    }
                    .accessibilityIdentifier("onboarding.skip")
                    .accessibilityLabel("Skip")
                    .accessibilityHint("Skips setup and opens Home")
                    .accessibilityAddTraits(.isButton)
                }
            }
        }
        .sensoryFeedback(.success, trigger: stepCompletedTick)
        .sensoryFeedback(.selection, trigger: selectionTick)
        .sensoryFeedback(.selection, trigger: skipTick)
        .onAppear {
            let current = dataVM.trainingProgram.sessionsPerWeek
            sessionsPerWeek = min(max(1, current), 7)
            if telemetry.markStarted(now: Date()) {
                AnalyticsService.shared.trackOnboardingStarted()
            }
        }
    }

    private func finishWithAction(_ action: PostOnboardingRoutineAction, path: OnboardingCompletionPath) {
        dataVM.setTrainingSessionsPerWeek(sessionsPerWeek)
        userPreferences.markOnboardingComplete()
        AnalyticsService.shared.trackOnboardingCompleted(
            path: path,
            duration: telemetry.elapsed(now: Date())
        )
        onPostOnboarding?(action)
        isPresented = false
    }
}

#Preview("Welcome") {
    OnboardingWelcomeView(onGetStarted: {})
        .carbideScreen()
}

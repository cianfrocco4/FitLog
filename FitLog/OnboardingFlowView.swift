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
                        withAnimation { page = Page.startChoice.rawValue }
                    }
                case .startChoice:
                    OnboardingStartChoiceView(
                        onPlanWeek: {
                            withAnimation { page = Page.weeklyRhythm.rawValue }
                        },
                        onLogWorkout: {
                            finishWithAction(.homeNewWorkout, path: .logWorkout)
                        },
                        onExplore: {
                            finishWithAction(.none, path: .explore)
                        }
                    )
                case .weeklyRhythm:
                    OnboardingWeeklyRhythmView(sessionsPerWeek: $sessionsPerWeek) {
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
                        finishWithAction(.none, path: .skip)
                    }
                    .accessibilityIdentifier("onboarding.skip")
                    .accessibilityLabel("Skip")
                    .accessibilityHint("Skips setup and opens Home")
                    .accessibilityAddTraits(.isButton)
                }
            }
        }
        .onAppear {
            let current = dataVM.trainingProgram.sessionsPerWeek
            sessionsPerWeek = min(max(1, current), 7)
        }
    }

    private func finishWithAction(_ action: PostOnboardingRoutineAction, path: OnboardingCompletionPath) {
        dataVM.setTrainingSessionsPerWeek(sessionsPerWeek)
        userPreferences.markOnboardingComplete()
        AnalyticsService.shared.trackOnboardingCompleted(path: path)
        onPostOnboarding?(action)
        isPresented = false
    }
}

#Preview("Welcome") {
    OnboardingWelcomeView(onGetStarted: {})
        .carbideScreen()
}

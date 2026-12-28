//
//  ActiveWorkoutExerciseDetailSheet.swift
//  FitLog
//
//  Native half-sheet for form guide and exercise history from the logger title.
//

import SwiftUI

struct ActiveWorkoutExerciseDetailSheet: View {
    let exercise: Exercise?
    let exerciseId: UUID?
    let workoutExerciseId: UUID
    let displayName: String
    let completedSessions: [WorkoutSession]

    @Environment(\.dismiss) private var dismiss
    @Environment(ExerciseFormGuideService.self) private var formGuideService
    @EnvironmentObject private var aiService: AIService
    @EnvironmentObject private var userPreferences: UserPreferences
    @Environment(CurrentWorkoutSessionViewModel.self) private var currentVM
    @State private var selectedPane: Pane = .form
    @State private var showFullFormGuide = false
    @State private var coachViewModel = InSessionCoachViewModel()

    private enum Pane: String, CaseIterable, Identifiable {
        case form = "Form"
        case history = "History"
        case coach = "Coach"
        var id: String { rawValue }
    }

    /// Stable row identity. Catalog `exerciseId` changes after a Coach swap.
    private var focusedExerciseIndex: Int? {
        currentVM.currentSession?.exerciseLogs.firstIndex(where: { $0.workoutExercise.id == workoutExerciseId })
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Exercise detail", selection: $selectedPane) {
                    ForEach(Pane.allCases) { pane in
                        Text(pane.rawValue).tag(pane)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, CarbideSpacing.screenHorizontalMargin)
                .padding(.vertical, CarbideSpacing.xs)
                .accessibilityLabel("Form guide, history, and Coach")

                switch selectedPane {
                case .form:
                    formPane
                case .history:
                    historyPane
                case .coach:
                    if let focusedExerciseIndex {
                        ActiveWorkoutCoachPane(
                            exerciseIndex: focusedExerciseIndex,
                            viewModel: coachViewModel
                        )
                    } else {
                        ContentUnavailableView(
                            "Exercise unavailable",
                            systemImage: "figure.strengthtraining.traditional",
                            description: Text("This exercise is no longer in the current workout.")
                        )
                    }
                }
            }
            .background(FitlogPalette.canvas)
            .navigationTitle(displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Done")
                            .carbideTapTarget()
                    }
                    .carbideToolbarTextButton()
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .environment(\.fitlogOpenInSessionCoach) {
            selectedPane = .coach
        }
        .sheet(isPresented: $showFullFormGuide) {
            if let exercise {
                ExerciseFormGuideSheet(exercise: exercise)
                    .environment(formGuideService)
                    .environmentObject(aiService)
                    .environmentObject(userPreferences)
            }
        }
    }

    @ViewBuilder
    private var formPane: some View {
        if let exercise, exercise.modality != .cardio {
            ScrollView {
                ExerciseFormGuideCompactView(
                    exercise: exercise,
                    idleStyle: .poster
                ) {
                    showFullFormGuide = true
                }
                .padding(CarbideSpacing.screenHorizontalMargin)
            }
        } else {
            ContentUnavailableView(
                "Form guide unavailable",
                systemImage: "figure.strengthtraining.traditional",
                description: Text("This exercise does not have a form demonstration.")
            )
        }
    }

    @ViewBuilder
    private var historyPane: some View {
        if let exerciseId {
            let lists = ActiveWorkoutExerciseHistoryPresentation.lists(from: completedSessions)
            ExerciseHistoryDetailView(
                exerciseId: exerciseId,
                rangeSessions: lists.rangeSessions,
                allSessionsSorted: lists.allSessionsSorted
            )
        } else {
            ContentUnavailableView(
                "No history yet",
                systemImage: "clock",
                description: Text("Log this exercise to start building history.")
            )
        }
    }
}

//
//  HomeActiveWorkoutCard.swift
//  FitLog
//
//  Enriched in-progress workout card with progress and quick actions.
//

import SwiftUI

struct HomeActiveWorkoutCard: View {
    @Environment(CurrentWorkoutSessionViewModel.self) var currentVM
    @Environment(DataManager.self) var dataVM
    @Environment(\.displayScale) private var displayScale

    let onOpen: () -> Void
    let onFinish: () -> Void

    @State private var pulsePhase = false
    @State private var pauseResumeHapticTick = 0

    private var session: WorkoutSession? { currentVM.currentSession }

    private var completedExerciseCount: Int {
        HomeActiveWorkoutProgress.completedExerciseCount(in: session?.exerciseLogs ?? [])
    }

    private var totalExerciseCount: Int {
        HomeActiveWorkoutProgress.countableExerciseCount(in: session?.exerciseLogs ?? [])
    }

    private var progressFraction: Double {
        HomeActiveWorkoutProgress.progressFraction(
            completed: completedExerciseCount,
            total: totalExerciseCount
        )
    }

    private var currentExerciseName: String {
        guard let session,
              let primaryId = currentVM.primaryActiveExerciseId,
              let log = session.exerciseLogs.first(where: { $0.workoutExercise.exerciseId == primaryId })
        else { return "Getting started" }
        return dataVM.displayName(for: log.workoutExercise)
    }

    private var loggedSetCount: Int {
        session?.exerciseLogs.reduce(0) { $0 + $1.loggedSets.count } ?? 0
    }

    private var shouldShowLoggingHint: Bool {
        loggedSetCount == 0
    }

    private var activeSessionSubtitle: String {
        var parts = [currentVM.workoutElapsedFormatted, currentExerciseName]
        if currentVM.isWorkoutPaused {
            parts.append("Paused")
        }
        if totalExerciseCount > 0 {
            parts.append("\(completedExerciseCount)/\(totalExerciseCount)")
        }
        if shouldShowLoggingHint {
            parts.append("Log Sets")
        }
        return parts.joined(separator: " · ")
    }

    private var activeWorkoutOpenAccessibilityLabel: String {
        var parts = ["Workout in progress"]
        if let name = session?.workout.name, !name.isEmpty {
            parts.append(name)
        }
        parts.append("Now \(currentExerciseName)")
        parts.append(currentVM.workoutElapsedFormatted)
        if currentVM.isWorkoutPaused {
            parts.append("Paused")
        }
        if totalExerciseCount > 0 {
            parts.append("\(completedExerciseCount) of \(totalExerciseCount) exercises")
        }
        return parts.joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: onOpen) {
                HStack(spacing: CarbideSpacing.sm) {
                    Circle()
                        .fill(FitlogPalette.success)
                        .frame(width: 8, height: 8)
                        .opacity(pulsePhase ? 1 : 0.45)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(session?.workout.name ?? "Workout in progress")
                            .carbideSectionHeader()
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(activeSessionSubtitle)
                            .carbideCaption()
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.tertiary)
                }
                .carbideTapTarget()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(activeWorkoutOpenAccessibilityLabel)
            .accessibilityHint("Opens exercise logging for the current workout")

            if totalExerciseCount > 0 {
                ProgressView(value: progressFraction)
                    .tint(FitlogPalette.success)
                    .accessibilityLabel("Exercise progress, \(completedExerciseCount) of \(totalExerciseCount)")
            }

            HStack(spacing: 10) {
                Button {
                    if currentVM.isWorkoutPaused {
                        currentVM.resumeWorkout()
                    } else {
                        currentVM.pauseWorkout()
                    }
                    pauseResumeHapticTick += 1
                } label: {
                    Label(
                        currentVM.isWorkoutPaused ? "Resume" : "Pause",
                        systemImage: currentVM.isWorkoutPaused ? "play.fill" : "pause.fill"
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel(
                    WorkoutSessionCompactChromeAccessibility.pauseResumeLabel(
                        isPaused: currentVM.isWorkoutPaused
                    )
                )
                .accessibilityHint(
                    WorkoutSessionCompactChromeAccessibility.pauseResumeHint(
                        isPaused: currentVM.isWorkoutPaused
                    )
                )

                Button(action: onOpen) {
                    Label("Log Sets", systemImage: "arrow.up.circle")
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(FitlogPalette.success)
                .accessibilityLabel("Log Sets")
                .accessibilityHint("Opens the workout sheet to record sets")

                Button(role: .destructive, action: onFinish) {
                    Label("Finish", systemImage: "checkmark.circle")
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Finish workout")
                .accessibilityHint("Starts finish checks; saves to history if you confirm")
            }
            .padding(.top, CarbideSpacing.xxs)
        }
        .padding(.vertical, CarbideSpacing.xxs)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(FitlogPalette.success.opacity(0.45))
                .frame(height: CarbideSpacing.hairlineDividerHeight(displayScale: displayScale))
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                pulsePhase = true
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: pauseResumeHapticTick)
    }
}

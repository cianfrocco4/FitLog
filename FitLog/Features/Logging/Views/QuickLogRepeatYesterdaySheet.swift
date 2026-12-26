//
//  QuickLogRepeatYesterdaySheet.swift
//  FitLog
//
//  Shown from the quick-log deep link when yesterday has a completed session.
//

import SwiftUI

struct QuickLogRepeatYesterdaySheet: View {
    let session: WorkoutSession
    let hasWorkoutInProgress: Bool
    let onRepeat: () -> Void
    let onOther: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var repeatTick = 0

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                sessionCard
                Text("Starts a new session today with the same exercises. Last sets are filled in and ready to log.")
                    .font(.subheadline)
                    .foregroundStyle(FitlogPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                repeatButton
                otherButton
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(FitlogPalette.canvas)
            .navigationTitle("Quick log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .accessibilityHint("Closes quick log without starting a workout")
                        .carbideToolbarTextButton()
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.success, trigger: repeatTick)
    }

    private var sessionCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Yesterday")
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.accent)
                .accessibilityAddTraits(.isHeader)
            Text(session.workout.name)
                .font(.title3.weight(.semibold))
                .foregroundStyle(FitlogPalette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text(detailLine)
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FitlogPalette.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(FitlogPalette.cardBorder, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }

    private var repeatButton: some View {
        Button {
            repeatTick += 1
            onRepeat()
        } label: {
            Text("Repeat yesterday")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .foregroundStyle(FitlogPalette.obsidian)
                .background(FitlogPalette.ice, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Repeat yesterday")
        .accessibilityHint("Starts a new workout today from yesterday’s session. Yesterday’s log stays unchanged.")
    }

    private var otherButton: some View {
        Button(action: onOther) {
            Text(hasWorkoutInProgress ? "Open current workout" : "Start a different workout")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .foregroundStyle(FitlogPalette.primaryText)
                .background(FitlogPalette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(FitlogPalette.cardBorder, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityHint(
            hasWorkoutInProgress
                ? "Opens the workout that is already in progress"
                : "Opens the new workout screen"
        )
    }

    private var detailLine: String {
        let exercises = session.exerciseLogs.count
        let sets = session.exerciseLogs.reduce(0) { $0 + $1.loggedSets.count }
        let when = (session.endTime ?? session.startTime).formatted(date: .omitted, time: .shortened)
        if exercises == 0 {
            return "No exercises logged · \(when)"
        }
        let exerciseWord = exercises == 1 ? "exercise" : "exercises"
        let setWord = sets == 1 ? "set" : "sets"
        return "\(exercises) \(exerciseWord) · \(sets) \(setWord) · \(when)"
    }
}

#Preview("Dark") {
    QuickLogRepeatYesterdaySheet(
        session: QuickLogRepeatYesterdaySheetPreview.session,
        hasWorkoutInProgress: false,
        onRepeat: {},
        onOther: {}
    )
    .preferredColorScheme(.dark)
}

#Preview("Light") {
    QuickLogRepeatYesterdaySheet(
        session: QuickLogRepeatYesterdaySheetPreview.session,
        hasWorkoutInProgress: true,
        onRepeat: {},
        onOther: {}
    )
    .preferredColorScheme(.light)
}

private enum QuickLogRepeatYesterdaySheetPreview {
    static var session: WorkoutSession {
        let exercise = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: "Bench Press")),
            recommendedSets: 3,
            recommendedReps: "8"
        )
        let set = LoggedSet(
            id: UUID(),
            weight: 135,
            reps: 8,
            restTime: 90,
            timestamp: Date(),
            setType: .working
        )
        return WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push", exercises: [exercise]),
            startTime: Date().addingTimeInterval(-86_400),
            endTime: Date().addingTimeInterval(-80_000),
            exerciseLogs: [
                ExerciseLog(id: UUID(), workoutExercise: exercise, loggedSets: [set, set])
            ]
        )
    }
}

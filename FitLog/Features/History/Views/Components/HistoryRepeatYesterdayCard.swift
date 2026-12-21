//
//  HistoryRepeatYesterdayCard.swift
//  FitLog
//
//  Visible Repeat yesterday CTA on History. Complements swipe-to-repeat
//  and the widget quick-log sheet so users do not have to bounce to Home.
//  Styled as a History list section (hairline), not a nested card.
//

import SwiftUI

struct HistoryRepeatYesterdayCard: View {
    let session: WorkoutSession
    let onRepeat: () -> Void

    @State private var repeatTick = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(HistoryRepeatYesterdaySummary.caption)
                .font(.caption.weight(.semibold))
                .foregroundStyle(FitlogPalette.accent)
                .accessibilityAddTraits(.isHeader)

            Text(session.workout.name)
                .font(.body.weight(.semibold))
                .foregroundStyle(FitlogPalette.primaryText)
                .fixedSize(horizontal: false, vertical: true)

            Text(HistoryRepeatYesterdaySummary.detailLine(for: session))
                .font(.subheadline)
                .foregroundStyle(FitlogPalette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                repeatTick += 1
                onRepeat()
            } label: {
                Text(HistoryRepeatYesterdaySummary.buttonTitle)
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityLabel(HistoryRepeatYesterdaySummary.buttonTitle)
            .accessibilityHint(HistoryRepeatYesterdaySummary.accessibilityHint)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(FitLogA11yID.historyRepeatYesterday)
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .sensoryFeedback(.success, trigger: repeatTick)
    }
}

#Preview("Dark") {
    List {
        Section {
            HistoryRepeatYesterdayCard(
                session: HistoryRepeatYesterdayCardPreview.session,
                onRepeat: {}
            )
        }
    }
    .listStyle(.plain)
    .preferredColorScheme(.dark)
}

#Preview("Light") {
    List {
        Section {
            HistoryRepeatYesterdayCard(
                session: HistoryRepeatYesterdayCardPreview.session,
                onRepeat: {}
            )
        }
    }
    .listStyle(.plain)
    .preferredColorScheme(.light)
}

private enum HistoryRepeatYesterdayCardPreview {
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
            timestamp: Date().addingTimeInterval(-86_400),
            setType: .working
        )
        return WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push A", exercises: [exercise]),
            startTime: Date().addingTimeInterval(-86_400),
            endTime: Date().addingTimeInterval(-80_000),
            exerciseLogs: [
                ExerciseLog(id: UUID(), workoutExercise: exercise, loggedSets: [set, set, set])
            ]
        )
    }
}

//
//  HomeRecentWorkoutsRow.swift
//  FitLog
//
//  Horizontal quick-start row for recently completed workouts.
//

import SwiftUI

struct HomeRecentWorkoutsRow: View {
    let workouts: [Workout]
    let lastCompletedDates: [UUID: Date]
    let onStart: (Workout) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: CarbideSpacing.xs) {
            Text("Quick start")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: CarbideSpacing.xs) {
                    ForEach(workouts) { workout in
                        Button {
                            onStart(workout)
                        } label: {
                            HomeRecentWorkoutChip(
                                workout: workout,
                                lastDone: lastCompletedDates[workout.id]
                            )
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button {
                                onStart(workout)
                            } label: {
                                Label("Start workout", systemImage: "play.fill")
                            }
                        }
                        .accessibilityHint("Starts this workout immediately")
                    }
                }
            }
        }
        .padding(.vertical, CarbideSpacing.pillVerticalPadding)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(FitlogPalette.hairline)
                .frame(height: CarbideSpacing.hairlineDividerHeight)
        }
    }
}

private struct HomeRecentWorkoutChip: View {
    let workout: Workout
    let lastDone: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(workout.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Text(HomeWorkoutFormatting.lastDoneLabel(for: lastDone))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, CarbideSpacing.pillHorizontalPadding)
        .padding(.vertical, CarbideSpacing.pillVerticalPadding)
        .background(FitlogPalette.subtleFill.opacity(0.7), in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(workout.name), \(HomeWorkoutFormatting.lastDoneLabel(for: lastDone))")
    }
}

#if DEBUG
#Preview("Recent row") {
    HomeRecentWorkoutsRow(
        workouts: [
            Workout(id: UUID(), name: "Push Day", exercises: [], workoutKind: .strength),
            Workout(id: UUID(), name: "Easy Run", exercises: [], workoutKind: .cardio)
        ],
        lastCompletedDates: [:],
        onStart: { _ in }
    )
    .padding()
}
#endif

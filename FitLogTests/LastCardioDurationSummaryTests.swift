//
//  LastCardioDurationSummaryTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct LastCardioDurationSummaryTests {

    @Test func wholeMinutesUseMinCopy() {
        #expect(LastCardioDurationSummary.compactDuration(seconds: 45 * 60) == "45 min")
        #expect(LastCardioDurationSummary.summaryLine(seconds: 45 * 60) == "Last: 45 min")
        #expect(LastCardioDurationSummary.summaryLine(seconds: 0) == nil)
        #expect(LastCardioDurationSummary.summaryLine(seconds: -12) == nil)
    }

    @Test func hoursAndMinutesStayReadable() {
        #expect(LastCardioDurationSummary.compactDuration(seconds: 3600) == "1 hr")
        #expect(LastCardioDurationSummary.compactDuration(seconds: 90 * 60) == "1 hr 30 min")
        #expect(LastCardioDurationSummary.compactDuration(seconds: 12) == "12 sec")
        #expect(LastCardioDurationSummary.compactDuration(seconds: 90) == "1 min 30 sec")
    }

    @Test func zone2SessionShowsLastDurationOnCardioWorkout() {
        let run = cardioExercise(name: "Easy Run")
        let zone2 = cardioWorkout(name: "Zone 2 · 45 min", exercise: run)
        let sessions = [
            completedCardioSession(
                workout: zone2,
                exercise: run,
                ended: daysAgo(1),
                durationSec: 45 * 60,
                origin: .workout(zone2.id)
            )
        ]

        let line = LastCardioDurationSummary.summaryLine(
            for: zone2,
            sessions: sessions,
            library: [run]
        )
        #expect(line == "Last: 45 min")
        #expect(
            LastCardioDurationSummary.accessibilityLabel(
                for: zone2,
                sessions: sessions,
                library: [run]
            ) == "Last duration 45 minutes"
        )
    }

    @Test func prefersMostRecentMatchingSession() {
        let run = cardioExercise(name: "Easy Run")
        let zone2 = cardioWorkout(name: "Zone 2 · 45 min", exercise: run)
        let older = completedCardioSession(
            workout: zone2,
            exercise: run,
            ended: daysAgo(3),
            durationSec: 30 * 60,
            origin: .workout(zone2.id)
        )
        let newer = completedCardioSession(
            workout: zone2,
            exercise: run,
            ended: daysAgo(1),
            durationSec: 50 * 60,
            origin: .workout(zone2.id)
        )

        let line = LastCardioDurationSummary.summaryLine(
            for: zone2,
            sessions: [older, newer],
            library: [run]
        )
        #expect(line == "Last: 50 min")
    }

    @Test func ignoresOtherWorkoutsAndUnfinishedSessions() {
        let run = cardioExercise(name: "Easy Run")
        let zone2 = cardioWorkout(name: "Zone 2 · 45 min", exercise: run)
        let tempo = cardioWorkout(name: "Tempo", exercise: run)
        let other = completedCardioSession(
            workout: tempo,
            exercise: run,
            ended: daysAgo(0),
            durationSec: 20 * 60,
            origin: .workout(tempo.id)
        )
        let open = WorkoutSession(
            id: UUID(),
            workout: zone2,
            startTime: daysAgo(0),
            endTime: nil,
            exerciseLogs: [
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: WorkoutExercise(id: UUID(), exercise: run),
                    loggedSets: [steady(durationSec: 600, at: daysAgo(0))]
                )
            ],
            sessionPlanOrigin: .workout(zone2.id)
        )

        #expect(
            LastCardioDurationSummary.summaryLine(
                for: zone2,
                sessions: [other, open],
                library: [run]
            ) == nil
        )
    }

    @Test func legacySessionWithoutPlanOriginStillMatchesWorkoutId() {
        let run = cardioExercise(name: "Easy Run")
        let zone2 = cardioWorkout(name: "Zone 2 · 45 min", exercise: run)
        let session = completedCardioSession(
            workout: zone2,
            exercise: run,
            ended: daysAgo(2),
            durationSec: 40 * 60,
            origin: nil
        )

        #expect(
            LastCardioDurationSummary.summaryLine(
                for: zone2,
                sessions: [session],
                library: [run]
            ) == "Last: 40 min"
        )
    }

    @Test func strengthWorkoutHasNoCardioLine() {
        let bench = Exercise(
            id: UUID(),
            name: "Bench Press",
            description: "",
            targetedMuscles: [],
            exerciseRole: .compound,
            modality: .strength
        )
        let push = Workout(
            id: UUID(),
            name: "Push A",
            exercises: [WorkoutExercise(id: UUID(), exercise: bench)],
            workoutKind: .strength
        )
        let session = completedCardioSession(
            workout: push,
            exercise: bench,
            ended: daysAgo(0),
            durationSec: 600,
            origin: .workout(push.id)
        )

        #expect(
            LastCardioDurationSummary.summaryLine(
                for: push,
                sessions: [session],
                library: [bench]
            ) == nil
        )
    }

    @Test func skipsIntervalRestAndWarmupOnlyCardio() {
        let run = cardioExercise(name: "Easy Run")
        let zone2 = cardioWorkout(name: "Zone 2 · 45 min", exercise: run)
        let restOnly = LoggedSet(
            id: UUID(),
            weight: 0,
            reps: 0,
            restTime: 0,
            timestamp: daysAgo(0),
            setType: .intervalRest,
            cardioMetrics: CardioMetrics(durationSec: 90, source: .timer)
        )
        let warmupOnly = LoggedSet(
            id: UUID(),
            weight: 0,
            reps: 0,
            restTime: 0,
            timestamp: daysAgo(0),
            setType: .warmup,
            cardioMetrics: CardioMetrics(durationSec: 180, source: .timer)
        )
        let session = WorkoutSession(
            id: UUID(),
            workout: zone2,
            startTime: daysAgo(0).addingTimeInterval(-3_600),
            endTime: daysAgo(0),
            exerciseLogs: [
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: WorkoutExercise(id: UUID(), exercise: run),
                    loggedSets: [restOnly, warmupOnly]
                )
            ],
            sessionPlanOrigin: .workout(zone2.id)
        )

        #expect(
            LastCardioDurationSummary.summaryLine(
                for: zone2,
                sessions: [session],
                library: [run]
            ) == nil
        )
    }

    @Test func keyedLinesSkipWorkoutsWithoutDuration() {
        let run = cardioExercise(name: "Easy Run")
        let zone2 = cardioWorkout(name: "Zone 2 · 45 min", exercise: run)
        let empty = cardioWorkout(name: "Easy Bike", exercise: run)
        let sessions = [
            completedCardioSession(
                workout: zone2,
                exercise: run,
                ended: daysAgo(1),
                durationSec: 42 * 60,
                origin: .workout(zone2.id)
            )
        ]
        let lines = LastCardioDurationSummary.summaryLinesByWorkoutID(
            workouts: [zone2, empty],
            sessions: sessions,
            library: [run]
        )
        #expect(lines[zone2.id] == "Last: 42 min")
        #expect(lines[empty.id] == nil)
    }
}

private func daysAgo(_ days: Int) -> Date {
    Date(timeIntervalSince1970: 1_700_000_000).addingTimeInterval(TimeInterval(-days * 86_400))
}

private func cardioExercise(name: String) -> Exercise {
    Exercise(
        id: UUID(),
        name: name,
        description: "",
        targetedMuscles: [],
        exerciseRole: .accessory,
        modality: .cardio
    )
}

private func cardioWorkout(name: String, exercise: Exercise) -> Workout {
    Workout(
        id: UUID(),
        name: name,
        exercises: [WorkoutExercise(id: UUID(), exercise: exercise)],
        workoutKind: .cardio
    )
}

private func steady(durationSec: Int, at timestamp: Date) -> LoggedSet {
    LoggedSet(
        id: UUID(),
        weight: 0,
        reps: 0,
        restTime: 0,
        timestamp: timestamp,
        setType: .steadyState,
        cardioMetrics: CardioMetrics(durationSec: durationSec, source: .timer)
    )
}

private func completedCardioSession(
    workout: Workout,
    exercise: Exercise,
    ended: Date,
    durationSec: Int,
    origin: WorkoutPlanRef?
) -> WorkoutSession {
    WorkoutSession(
        id: UUID(),
        workout: workout,
        startTime: ended.addingTimeInterval(-3_600),
        endTime: ended,
        exerciseLogs: [
            ExerciseLog(
                id: UUID(),
                workoutExercise: WorkoutExercise(id: UUID(), exercise: exercise),
                loggedSets: [steady(durationSec: durationSec, at: ended)]
            )
        ],
        sessionPlanOrigin: origin
    )
}

//
//  LastWorkingWeightSummaryTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct LastWorkingWeightSummaryTests {

    @Test func standardWeightedSet() {
        let bench = exercise(name: "Bench Press", role: .compound)
        let workout = workout(rows: [row(bench)])
        let sessions = [
            completedSession(
                ended: daysAgo(0),
                exercise: bench,
                sets: [working(weight: 185, reps: 8, at: daysAgo(0))]
            )
        ]

        let line = LastWorkingWeightSummary.summaryLine(
            for: workout,
            sessions: sessions,
            library: [bench],
            unit: .pounds
        )

        #expect(line == "Last: 185 lb × 8 · Bench Press")
    }

    @Test func fractionalPoundsKeepSingleDecimalAndDropPointZero() {
        let exact = LastWorkingWeightSummary.summaryLine(
            weightPounds: 185,
            reps: 8,
            exerciseName: "Bench Press",
            unit: .pounds
        )
        let half = LastWorkingWeightSummary.summaryLine(
            weightPounds: 182.5,
            reps: 5,
            exerciseName: "Bench Press",
            unit: .pounds
        )

        #expect(exact == "Last: 185 lb × 8 · Bench Press")
        #expect(exact?.contains("185.0") == false)
        #expect(half == "Last: 182.5 lb × 5 · Bench Press")
    }

    @Test func metricUsesKilogramsAndSharedDisplayFormatting() {
        let stored = 185.0
        let display = WeightStoreConversion.displayValue(storedPounds: stored, unit: .kilograms)
        let formatted = WeightStoreConversion.formatDisplay(display)
        let line = LastWorkingWeightSummary.summaryLine(
            weightPounds: stored,
            reps: 8,
            exerciseName: "Bench Press",
            unit: .kilograms
        )

        #expect(line == "Last: \(formatted) kg × 8 · Bench Press")
        #expect(line?.contains(" lb") == false)
        #expect(formatted.hasSuffix(".0") == false)

        let roundTripPounds = WeightStoreConversion.storedPounds(displayValue: 80, unit: .kilograms)
        let roundTrip = LastWorkingWeightSummary.summaryLine(
            weightPounds: roundTripPounds,
            reps: 5,
            exerciseName: "Squat",
            unit: .kilograms
        )
        let roundTripDisplay = WeightStoreConversion.formatDisplay(
            WeightStoreConversion.displayValue(storedPounds: roundTripPounds, unit: .kilograms)
        )
        #expect(roundTrip == "Last: \(roundTripDisplay) kg × 5 · Squat")
    }

    @Test func multipleSetsUseFirstWorkingSetFromTheLatestSession() {
        let bench = exercise(name: "Bench Press", role: .compound)
        let workout = workout(rows: [row(bench)])
        let today = daysAgo(0)
        let yesterday = daysAgo(1)
        let sessions = [
            completedSession(
                ended: yesterday,
                exercise: bench,
                sets: [working(weight: 225, reps: 3, at: yesterday)]
            ),
            completedSession(
                ended: today,
                exercise: bench,
                sets: [
                    set(weight: 95, reps: 10, type: .warmup, at: today),
                    working(weight: 185, reps: 8, at: today.addingTimeInterval(60)),
                    working(weight: 175, reps: 8, at: today.addingTimeInterval(120)),
                    set(weight: 185, reps: 4, type: .failure, at: today.addingTimeInterval(180))
                ]
            )
        ]

        let line = LastWorkingWeightSummary.summaryLine(
            for: workout,
            sessions: sessions,
            library: [bench],
            unit: .pounds
        )

        #expect(line == "Last: 185 lb × 8 · Bench Press")
    }

    @Test func noHistoryReturnsNil() {
        let bench = exercise(name: "Bench Press", role: .compound)
        let other = exercise(name: "Squat", role: .compound)
        let workout = workout(rows: [row(bench)])

        #expect(
            LastWorkingWeightSummary.summaryLine(
                for: workout,
                sessions: [],
                library: [bench],
                unit: .pounds
            ) == nil
        )
        #expect(
            LastWorkingWeightSummary.summaryLine(
                for: workout,
                sessions: [
                    completedSession(
                        ended: daysAgo(0),
                        exercise: other,
                        sets: [working(weight: 315, reps: 5, at: daysAgo(0))]
                    )
                ],
                library: [bench, other],
                unit: .pounds
            ) == nil
        )
        #expect(
            LastWorkingWeightSummary.summaryLine(
                for: workout,
                sessions: [
                    completedSession(
                        ended: daysAgo(0),
                        exercise: bench,
                        sets: [
                            set(weight: 95, reps: 8, type: .warmup, at: daysAgo(0)),
                            set(weight: 185, reps: 3, type: .failure, at: daysAgo(0)),
                            set(weight: 0, reps: 30, type: .timed, at: daysAgo(0))
                        ]
                    )
                ],
                library: [bench],
                unit: .pounds
            ) == nil
        )
    }

    @Test func unfinishedSessionDoesNotCount() {
        let bench = exercise(name: "Bench Press", role: .compound)
        let workout = workout(rows: [row(bench)])
        let open = WorkoutSession(
            id: UUID(),
            workout: workout,
            startTime: daysAgo(0),
            endTime: nil,
            exerciseLogs: [
                ExerciseLog(
                    id: UUID(),
                    workoutExercise: row(bench),
                    loggedSets: [working(weight: 185, reps: 8, at: daysAgo(0))]
                )
            ]
        )

        #expect(
            LastWorkingWeightSummary.summaryLine(
                for: workout,
                sessions: [open],
                library: [bench],
                unit: .pounds
            ) == nil
        )
    }

    @Test func bodyweightHistoryOnTheMainLiftOmitsZeroWeight() {
        let pullUp = exercise(name: "Pull-Up", role: .compound)
        let workout = workout(rows: [row(pullUp)])
        let line = LastWorkingWeightSummary.summaryLine(
            for: workout,
            sessions: [
                completedSession(
                    ended: daysAgo(0),
                    exercise: pullUp,
                    sets: [working(weight: 0, reps: 8, at: daysAgo(0))]
                )
            ],
            library: [pullUp],
            unit: .pounds
        )

        #expect(line == "Last: BW × 8 · Pull-Up")
    }

    @Test func bodyweightAndRepsOnlyOmitZeroWeight() {
        let pullUp = LastWorkingWeightSummary.summaryLine(
            weightPounds: 0,
            reps: 8,
            exerciseName: "Pull-Up",
            unit: .pounds
        )
        let noisyZero = LastWorkingWeightSummary.summaryLine(
            weightPounds: 0.0001,
            reps: 12,
            exerciseName: "Push-Up",
            unit: .kilograms
        )
        let emptyName = LastWorkingWeightSummary.summaryLine(
            weightPounds: 0,
            reps: 8,
            exerciseName: "  \n",
            unit: .pounds
        )

        #expect(pullUp == "Last: BW × 8 · Pull-Up")
        #expect(pullUp?.contains("0 lb") == false)
        #expect(pullUp?.contains("0.0") == false)
        #expect(noisyZero == "Last: BW × 12 · Push-Up")
        #expect(noisyZero?.contains("kg") == false)
        #expect(emptyName == nil)
    }

    @Test func assistedNegativeLoadKeepsSignAndUnit() {
        let line = LastWorkingWeightSummary.summaryLine(
            weightPounds: -25,
            reps: 6,
            exerciseName: "Dip",
            unit: .pounds
        )
        #expect(line == "Last: -25 lb × 6 · Dip")
    }

    @Test func mainLiftPrefersFirstCompoundOverEarlierAccessoryAndCardio() {
        let run = exercise(name: "Easy Run", role: .accessory, modality: .cardio)
        let curl = exercise(name: "Curl", role: .accessory)
        let bench = exercise(name: "Bench Press", role: .compound)
        let fly = exercise(name: "Fly", role: .isolation)
        let workout = workout(rows: [
            row(run, cardio: CardioPrescription(kind: .steadyState, targetDurationSec: 20 * 60)),
            row(curl),
            row(bench),
            row(fly)
        ])

        let lift = LastWorkingWeightSummary.mainLift(
            in: workout,
            library: [run, curl, bench, fly]
        )

        #expect(lift?.exerciseId == bench.id)
        #expect(lift?.name == "Bench Press")
    }

    @Test func mainLiftFallsBackToFirstStrengthWhenNoCompoundExists() {
        let curl = exercise(name: "Curl", role: .accessory)
        let raise = exercise(name: "Lateral Raise", role: .isolation)
        let workout = workout(rows: [row(curl), row(raise)])

        let lift = LastWorkingWeightSummary.mainLift(in: workout, library: [curl, raise])

        #expect(lift?.exerciseId == curl.id)
        #expect(lift?.name == "Curl")
    }

    @Test func cardioOnlyWorkoutHasNoMainLift() {
        let run = exercise(name: "Easy Run", role: .accessory, modality: .cardio)
        let workout = workout(
            rows: [row(run, cardio: CardioPrescription(kind: .steadyState, targetDurationSec: 30 * 60))],
            kind: .cardio
        )

        #expect(LastWorkingWeightSummary.mainLift(in: workout, library: [run]) == nil)
        #expect(
            LastWorkingWeightSummary.summaryLine(
                for: workout,
                sessions: [
                    completedSession(
                        ended: daysAgo(0),
                        exercise: run,
                        sets: [working(weight: 0, reps: 1, at: daysAgo(0))]
                    )
                ],
                library: [run],
                unit: .pounds
            ) == nil
        )
    }

    @Test func flexibleCompoundDefaultBeatsEarlierConcreteAccessory() {
        let curl = exercise(name: "Curl", role: .accessory)
        let benchId = UUID()
        let bench = exercise(id: benchId, name: "Bench Press", role: .compound)
        let slot = WorkoutExercise(
            id: UUID(),
            resolution: .flexible(
                SlotBlueprint(
                    label: "Press",
                    targetedMuscles: [.chest],
                    exerciseRole: .compound,
                    defaultExerciseId: benchId
                )
            )
        )
        let workout = workout(rows: [row(curl), slot])

        let lift = LastWorkingWeightSummary.mainLift(in: workout, library: [curl, bench])

        #expect(lift?.exerciseId == benchId)
        #expect(lift?.name == "Bench Press")
    }

    @Test func localDisplayNameOverridesLibraryName() {
        let bench = exercise(name: "Bench Press", role: .compound)
        let workout = workout(rows: [row(bench)])
        let line = LastWorkingWeightSummary.summaryLine(
            for: workout,
            sessions: [
                completedSession(
                    ended: daysAgo(0),
                    exercise: bench,
                    sets: [working(weight: 185, reps: 8, at: daysAgo(0))]
                )
            ],
            library: [bench],
            unit: .pounds,
            localNames: [bench.id: "Flat Bench"]
        )

        #expect(line == "Last: 185 lb × 8 · Flat Bench")
    }

    @Test func accessoryHistoryDoesNotStandInForAnUntrainedMainLift() {
        let curl = exercise(name: "Curl", role: .accessory)
        let bench = exercise(name: "Bench Press", role: .compound)
        let workout = workout(rows: [row(curl), row(bench)])
        let line = LastWorkingWeightSummary.summaryLine(
            for: workout,
            sessions: [
                completedSession(
                    ended: daysAgo(0),
                    exercise: curl,
                    sets: [working(weight: 30, reps: 12, at: daysAgo(0))]
                )
            ],
            library: [curl, bench],
            unit: .pounds
        )

        #expect(line == nil)
    }

    @Test func batchMapOmitsWorkoutsWithoutHistoryAndSharesALiftLookup() {
        let bench = exercise(name: "Bench Press", role: .compound)
        let push = workout(name: "Push A", rows: [row(bench)])
        let again = workout(name: "Push B", rows: [row(bench)])
        let empty = workout(name: "Legs", rows: [row(exercise(name: "Squat", role: .compound))])

        let lines = LastWorkingWeightSummary.summaryLinesByWorkoutID(
            workouts: [push, again, empty],
            sessions: [
                completedSession(
                    ended: daysAgo(0),
                    exercise: bench,
                    sets: [working(weight: 185, reps: 8, at: daysAgo(0))]
                )
            ],
            library: [bench],
            unit: .pounds
        )

        #expect(lines[push.id] == "Last: 185 lb × 8 · Bench Press")
        #expect(lines[again.id] == "Last: 185 lb × 8 · Bench Press")
        #expect(lines[empty.id] == nil)
        #expect(lines.values.allSatisfy { !$0.isEmpty })
    }
}

// MARK: - Fixtures

private func daysAgo(_ days: Int) -> Date {
    Date(timeIntervalSince1970: 1_700_000_000).addingTimeInterval(TimeInterval(-days * 86_400))
}

private func exercise(
    id: UUID = UUID(),
    name: String,
    role: ExerciseRole,
    modality: ExerciseModality = .strength
) -> Exercise {
    Exercise(
        id: id,
        name: name,
        description: "",
        targetedMuscles: [],
        exerciseRole: role,
        modality: modality
    )
}

private func row(_ exercise: Exercise, cardio: CardioPrescription? = nil) -> WorkoutExercise {
    WorkoutExercise(
        id: UUID(),
        exercise: exercise,
        cardioPrescription: cardio
    )
}

private func workout(
    name: String = "Push",
    rows: [WorkoutExercise],
    kind: WorkoutKind = .strength
) -> Workout {
    Workout(id: UUID(), name: name, exercises: rows, workoutKind: kind)
}

private func working(weight: Double, reps: Int, at timestamp: Date) -> LoggedSet {
    set(weight: weight, reps: reps, type: .working, at: timestamp)
}

private func set(weight: Double, reps: Int, type: ExerciseSetType, at timestamp: Date) -> LoggedSet {
    LoggedSet(
        id: UUID(),
        weight: weight,
        reps: reps,
        restTime: 90,
        timestamp: timestamp,
        setType: type
    )
}

private func completedSession(
    ended: Date,
    exercise: Exercise,
    sets: [LoggedSet]
) -> WorkoutSession {
    let exerciseRow = row(exercise)
    return WorkoutSession(
        id: UUID(),
        workout: workout(rows: [exerciseRow]),
        startTime: ended.addingTimeInterval(-3_600),
        endTime: ended,
        exerciseLogs: [
            ExerciseLog(id: UUID(), workoutExercise: exerciseRow, loggedSets: sets)
        ]
    )
}

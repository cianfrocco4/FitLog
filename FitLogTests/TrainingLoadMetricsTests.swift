//
//  TrainingLoadMetricsTests.swift
//  FitLogTests
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

struct TrainingLoadMetricsTests {

    @Test @MainActor func trainingLoadMetrics_excludesWarmupSets() throws {
        let container = try makeInMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let now = Date()
        dataVM.completedSessions = [
            makeSession(
                endedAt: now.addingTimeInterval(-3600),
                sets: [
                    (reps: 10, setType: .warmup, cardio: false),
                    (reps: 8, setType: .working, cardio: false),
                    (reps: 6, setType: .working, cardio: false)
                ]
            )
        ]

        let metrics = dataVM.trainingLoadMetrics(now: now)
        #expect(metrics.recentHardSets == 2)
    }

    @Test @MainActor func trainingLoadMetrics_ignoresSessionsOutside72hWindow() throws {
        let container = try makeInMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let now = Date()
        dataVM.completedSessions = [
            makeSession(
                endedAt: now.addingTimeInterval(-(73 * 3600)),
                sets: [(reps: 10, setType: .working, cardio: false)]
            ),
            makeSession(
                endedAt: now.addingTimeInterval(-(24 * 3600)),
                sets: [(reps: 5, setType: .working, cardio: false), (reps: 5, setType: .working, cardio: false)]
            )
        ]

        let metrics = dataVM.trainingLoadMetrics(now: now)
        #expect(metrics.recentHardSets == 2)
    }

    @Test @MainActor func trainingLoadMetrics_baselineUses28DayAverage() throws {
        let container = try makeInMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let now = Date()
        dataVM.completedSessions = (0..<7).map { dayOffset in
            makeSession(
                endedAt: now.addingTimeInterval(-Double(dayOffset * 24 * 3600)),
                sets: Array(repeating: (reps: 4, setType: .working, cardio: false), count: 3)
            )
        }

        let metrics = dataVM.trainingLoadMetrics(now: now)
        #expect(metrics.typicalHardSets72h >= 6)
    }

    @Test @MainActor func trainingLoadMetrics_excludesTimedHoldsAndCardio() throws {
        let container = try makeInMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let now = Date()
        dataVM.completedSessions = [
            makeSession(
                endedAt: now.addingTimeInterval(-3600),
                sets: [
                    (reps: 8, setType: .working, cardio: false),
                    (reps: 30, setType: .timed, cardio: false),
                    (reps: 0, setType: .steadyState, cardio: true),
                    (reps: 6, setType: .dropSet, cardio: false),
                    (reps: 5, setType: .failure, cardio: false),
                    (reps: 12, setType: .amrap, cardio: false)
                ]
            )
        ]

        let metrics = dataVM.trainingLoadMetrics(now: now)
        #expect(metrics.recentHardSets == 4)
    }

    @Test @MainActor func trainingLoadMetrics_ignoresEmptyRepWorkingSets() throws {
        let container = try makeInMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let now = Date()
        dataVM.completedSessions = [
            makeSession(
                endedAt: now.addingTimeInterval(-1800),
                sets: [
                    (reps: 0, setType: .working, cardio: false),
                    (reps: 8, setType: .working, cardio: false)
                ]
            )
        ]

        let metrics = dataVM.trainingLoadMetrics(now: now)
        #expect(metrics.recentHardSets == 1)
    }

    @Test @MainActor func morningCutoff_excludesSessionsEndingToday() throws {
        let container = try makeInMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let calendar = nyCalendar()
        let morning = date(2026, 6, 28, 8, 0, calendar: calendar)
        let dayStart = calendar.startOfDay(for: morning)
        dataVM.completedSessions = [
            makeSession(
                endedAt: dayStart.addingTimeInterval(-2 * 3600),
                sets: Array(repeating: (reps: 5, setType: .working, cardio: false), count: 4)
            ),
            makeSession(
                endedAt: morning.addingTimeInterval(3 * 3600),
                sets: Array(repeating: (reps: 5, setType: .working, cardio: false), count: 20)
            )
        ]

        let metrics = dataVM.trainingLoadMetrics(forMorningOf: morning, calendar: calendar)
        #expect(metrics.recentHardSets == 4)
    }

    @Test @MainActor func morningCutoff_tomorrowsWindowIncludesTodaysSets() throws {
        let container = try makeInMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let calendar = nyCalendar()
        let todayMorning = date(2026, 6, 28, 8, 0, calendar: calendar)
        let tomorrowMorning = date(2026, 6, 29, 8, 0, calendar: calendar)
        dataVM.completedSessions = [
            makeSession(
                endedAt: date(2026, 6, 28, 11, 30, calendar: calendar),
                sets: Array(repeating: (reps: 5, setType: .working, cardio: false), count: 16)
            )
        ]

        let today = dataVM.trainingLoadMetrics(forMorningOf: todayMorning, calendar: calendar)
        let tomorrow = dataVM.trainingLoadMetrics(forMorningOf: tomorrowMorning, calendar: calendar)
        #expect(today.recentHardSets == 0)
        #expect(tomorrow.recentHardSets == 16)
    }

    @Test @MainActor func morningCutoff_72hLowerBound() throws {
        let container = try makeInMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let calendar = nyCalendar()
        let morning = date(2026, 6, 28, 9, 0, calendar: calendar)
        let dayStart = calendar.startOfDay(for: morning)
        let lowerBound = dayStart.addingTimeInterval(-72 * 3600)
        dataVM.completedSessions = [
            makeSession(
                endedAt: lowerBound,
                sets: [(reps: 5, setType: .working, cardio: false)]
            ),
            makeSession(
                endedAt: lowerBound.addingTimeInterval(-1),
                sets: [(reps: 5, setType: .working, cardio: false), (reps: 5, setType: .working, cardio: false)]
            )
        ]

        let metrics = dataVM.trainingLoadMetrics(forMorningOf: morning, calendar: calendar)
        #expect(metrics.recentHardSets == 1)
    }

    @Test @MainActor func baseline_noHistory_usesPrior18() throws {
        let container = try makeInMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let calendar = nyCalendar()
        let morning = date(2026, 6, 28, 8, 0, calendar: calendar)
        dataVM.completedSessions = []

        let metrics = dataVM.trainingLoadMetrics(forMorningOf: morning, calendar: calendar)
        #expect(metrics.recentHardSets == 0)
        #expect(metrics.typicalHardSets72h == 18)
    }

    @Test @MainActor func baseline_establishedUser_matchesLegacy28DayAverage() throws {
        let container = try makeInMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let calendar = nyCalendar()
        let morning = date(2026, 6, 28, 8, 0, calendar: calendar)
        let dayStart = calendar.startOfDay(for: morning)
        dataVM.completedSessions = (1...28).map { offset in
            makeSession(
                endedAt: calendar.date(byAdding: .day, value: -offset, to: dayStart)!.addingTimeInterval(18 * 3600),
                sets: Array(repeating: (reps: 5, setType: .working, cardio: false), count: 4)
            )
        }

        let metrics = dataVM.trainingLoadMetrics(forMorningOf: morning, calendar: calendar)
        let total = 28.0 * 4.0
        let legacy = max(6.0, total / 28.0 * 3.0)
        #expect(metrics.typicalHardSets72h == legacy)
    }

    @Test @MainActor func coldStart_singleSession20Sets_tomorrowStaysModerateOrBetter() throws {
        try assertColdStartTomorrowStaysModerateOrBetter(hardSets: 20)
        try assertColdStartTomorrowStaysModerateOrBetter(hardSets: 16)
    }

    @MainActor
    private func assertColdStartTomorrowStaysModerateOrBetter(hardSets: Int) throws {
        let container = try makeInMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let calendar = nyCalendar()
        dataVM.completedSessions = [
            makeSession(
                endedAt: date(2026, 6, 28, 11, 0, calendar: calendar),
                sets: Array(repeating: (reps: 5, setType: .working, cardio: false), count: hardSets)
            )
        ]
        let tomorrow = date(2026, 6, 29, 8, 0, calendar: calendar)
        let metrics = dataVM.trainingLoadMetrics(forMorningOf: tomorrow, calendar: calendar)
        let inputs = ReadinessInputs(
            hrvSDNNMs: nil,
            hrvBaselineMs: nil,
            restingHeartRateBpm: nil,
            restingHeartRateBaselineBpm: nil,
            sleepHours: nil,
            restorativeSleepFraction: nil,
            recentHardSets: metrics.recentHardSets,
            typicalHardSets72h: metrics.typicalHardSets72h
        )
        let score = ReadinessScoreCalculator.calculate(inputs: inputs, dayKey: "2026-06-29")
        #expect(metrics.recentHardSets == hardSets)
        #expect(score.score >= 45)
        #expect(score.band != .low)
    }

    @MainActor
    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    private func makeSession(
        endedAt: Date,
        sets: [(reps: Int, setType: ExerciseSetType, cardio: Bool)]
    ) -> WorkoutSession {
        let workout = Workout(id: UUID(), name: "Test", exercises: [])
        let loggedSets = sets.map { spec in
            LoggedSet(
                id: UUID(),
                weight: spec.cardio ? 0 : 100,
                reps: spec.reps,
                restTime: 90,
                timestamp: endedAt,
                setType: spec.setType,
                cardioMetrics: spec.cardio
                    ? CardioMetrics(durationSec: 600, source: .manual)
                    : nil
            )
        }
        let exercise = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: "Bench")),
            defaultRestTime: 90,
            recommendedSets: 3,
            recommendedReps: "8"
        )
        return WorkoutSession(
            id: UUID(),
            workout: workout,
            startTime: endedAt.addingTimeInterval(-3600),
            endTime: endedAt,
            exerciseLogs: [ExerciseLog(id: UUID(), workoutExercise: exercise, loggedSets: loggedSets)]
        )
    }

    private func nyCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }
}

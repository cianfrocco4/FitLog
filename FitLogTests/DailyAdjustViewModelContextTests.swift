//
//  DailyAdjustViewModelContextTests.swift
//  FitLogTests
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

struct DailyAdjustViewModelContextTests {

    @Test @MainActor func contextUsesMorningLoadBeforeWorkout() throws {
        let fixture = try makeFixture()
        fixture.dataVM.completedSessions = [
            makeSession(
                endedAt: fixture.dayStart.addingTimeInterval(-6 * 3600),
                hardSetCount: 8
            )
        ]

        let context = fixture.viewModel.buildContext(
            dataVM: fixture.dataVM,
            readinessScore: nil,
            plannedWorkout: nil,
            now: fixture.now,
            calendar: fixture.calendar
        )
        let morning = fixture.dataVM.trainingLoadMetrics(
            forMorningOf: fixture.morningOf,
            calendar: fixture.calendar
        )

        #expect(morning.recentHardSets == 8)
        #expect(context.recentLoadSummary.contains("72h hard sets before today \(morning.recentHardSets)"))
        #expect(context.recentLoadSummary.contains("typical 72h \(Int(morning.typicalHardSets72h.rounded()))"))
        #expect(context.trainedTodaySessionCount == 0)
        #expect(context.trainedTodayHardSets == 0)
        #expect(context.trainedTodaySummary == "none yet")
        #expect(context.dayKey == TrainingProgramState.dayKey(for: fixture.now, calendar: fixture.calendar))
    }

    @Test @MainActor func contextExcludesTodaysCompletedWorkout() throws {
        let fixture = try makeFixture()
        fixture.dataVM.completedSessions = [
            makeSession(
                endedAt: fixture.dayStart.addingTimeInterval(-6 * 3600),
                hardSetCount: 8
            ),
            makeSession(
                endedAt: fixture.now.addingTimeInterval(-1800),
                hardSetCount: 16
            )
        ]

        let beforeToday = fixture.dataVM.trainingLoadMetrics(
            forMorningOf: fixture.morningOf,
            calendar: fixture.calendar
        )
        let context = fixture.viewModel.buildContext(
            dataVM: fixture.dataVM,
            readinessScore: nil,
            plannedWorkout: nil,
            now: fixture.now,
            calendar: fixture.calendar
        )

        #expect(beforeToday.recentHardSets == 8)
        #expect(context.recentLoadSummary.contains("72h hard sets before today 8"))
        #expect(context.trainedTodaySessionCount == 1)
        #expect(context.trainedTodayHardSets == 16)
    }

    @Test @MainActor func contextMatchesReadinessTrainingLoad() throws {
        let fixture = try makeFixture()
        fixture.dataVM.completedSessions = []

        let morning = fixture.dataVM.trainingLoadMetrics(
            forMorningOf: fixture.morningOf,
            calendar: fixture.calendar
        )
        let context = fixture.viewModel.buildContext(
            dataVM: fixture.dataVM,
            readinessScore: nil,
            plannedWorkout: nil,
            now: fixture.now,
            calendar: fixture.calendar
        )

        #expect(morning.recentHardSets == 0)
        #expect(morning.typicalHardSets72h == 18)
        #expect(
            context.recentLoadSummary
                == "72h hard sets before today \(morning.recentHardSets); typical 72h \(Int(morning.typicalHardSets72h.rounded()))"
        )

        fixture.dataVM.completedSessions = [
            makeSession(
                endedAt: fixture.now.addingTimeInterval(-20 * 3600),
                hardSetCount: 16
            )
        ]
        let afterHistory = fixture.dataVM.trainingLoadMetrics(
            forMorningOf: fixture.morningOf,
            calendar: fixture.calendar
        )
        let historyContext = fixture.viewModel.buildContext(
            dataVM: fixture.dataVM,
            readinessScore: nil,
            plannedWorkout: nil,
            now: fixture.now,
            calendar: fixture.calendar
        )
        #expect(afterHistory.recentHardSets == 16)
        #expect(
            historyContext.recentLoadSummary
                == "72h hard sets before today \(afterHistory.recentHardSets); typical 72h \(Int(afterHistory.typicalHardSets72h.rounded()))"
        )
    }

    @Test @MainActor func sessionEndingAfterMidnightCountsAsToday() throws {
        let fixture = try makeFixture()
        let start = fixture.calendar.date(byAdding: .hour, value: -9, to: fixture.dayStart)!
        let end = fixture.dayStart.addingTimeInterval(30 * 60)
        fixture.dataVM.completedSessions = [
            makeSession(startTime: start, endedAt: end, hardSetCount: 10)
        ]

        let context = fixture.viewModel.buildContext(
            dataVM: fixture.dataVM,
            readinessScore: nil,
            plannedWorkout: nil,
            now: fixture.now,
            calendar: fixture.calendar
        )
        let morning = fixture.dataVM.trainingLoadMetrics(
            forMorningOf: fixture.morningOf,
            calendar: fixture.calendar
        )

        #expect(end >= fixture.morningOf && end <= fixture.now)
        #expect(morning.recentHardSets == 0)
        #expect(context.recentLoadSummary.contains("72h hard sets before today 0"))
        #expect(context.trainedTodaySessionCount == 1)
        #expect(context.trainedTodayHardSets == 10)
    }

    @Test @MainActor func inProgressSessionNotCountedAsTrainedToday() throws {
        let fixture = try makeFixture()
        fixture.dataVM.completedSessions = [
            makeSession(
                startTime: fixture.now.addingTimeInterval(-3600),
                endedAt: nil,
                hardSetCount: 12
            )
        ]

        let context = fixture.viewModel.buildContext(
            dataVM: fixture.dataVM,
            readinessScore: nil,
            plannedWorkout: nil,
            now: fixture.now,
            calendar: fixture.calendar
        )

        #expect(context.trainedTodaySessionCount == 0)
        #expect(context.trainedTodayHardSets == 0)
        #expect(context.trainedTodaySummary == "none yet")
        #expect(context.recentLoadSummary.contains("72h hard sets before today 0"))
    }

    @Test func trainedTodaySummaryCopy() {
        var pack = DailyAdjustContextPack(
            dayKey: "2026-06-28",
            readinessScore: 70,
            readinessSummary: "Good",
            plannedWorkoutName: "Push",
            plannedWorkoutDetail: "Bench",
            recentLoadSummary: "72h hard sets before today 8; typical 72h 18",
            userNote: "",
            hasDynamicProgram: true
        )
        #expect(pack.trainedTodaySummary == "none yet")

        pack.trainedTodaySessionCount = 1
        pack.trainedTodayHardSets = 16
        #expect(
            pack.trainedTodaySummary
                == "1 workout completed, 16 hard sets (counts toward tomorrow's readiness, not today's score)"
        )

        pack.trainedTodaySessionCount = 2
        pack.trainedTodayHardSets = 20
        #expect(
            pack.trainedTodaySummary
                == "2 workouts completed, 20 hard sets (counts toward tomorrow's readiness, not today's score)"
        )
    }

    @Test func dailyAdjustHeuristicsUnchangedRegardlessOfLoadSummary() {
        let baseline = DailyAdjustContextPack(
            dayKey: "2026-06-28",
            readinessScore: 80,
            readinessSummary: "Good",
            plannedWorkoutName: "Push",
            plannedWorkoutDetail: "Bench",
            recentLoadSummary: "normal",
            userNote: "",
            hasDynamicProgram: true
        )
        var loaded = baseline
        loaded.recentLoadSummary = "72h hard sets before today 40; typical 72h 12"
        loaded.trainedTodaySessionCount = 2
        loaded.trainedTodayHardSets = 24

        let first = DailyAdjustHeuristics.proposal(for: baseline)
        let second = DailyAdjustHeuristics.proposal(for: loaded)
        #expect(first == second)
        #expect(first.changes.contains(where: { $0.kind == .keepAsPlanned }))
    }

    @MainActor
    private func makeFixture() throws -> (
        dataVM: DataManager,
        viewModel: DailyAdjustViewModel,
        calendar: Calendar,
        now: Date,
        morningOf: Date,
        dayStart: Date
    ) {
        let container = try makeInMemoryContainer()
        let dataVM = DataManager(modelContainer: container)
        let calendar = nyCalendar()
        let now = date(2026, 6, 28, 11, 0, calendar: calendar)
        let morningOf = calendar.startOfDay(for: now)
        return (dataVM, DailyAdjustViewModel(), calendar, now, morningOf, morningOf)
    }

    @MainActor
    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    private func makeSession(
        startTime: Date? = nil,
        endedAt: Date?,
        hardSetCount: Int
    ) -> WorkoutSession {
        let stamp = endedAt ?? startTime ?? Date()
        let workout = Workout(id: UUID(), name: "Test", exercises: [])
        let loggedSets = (0..<hardSetCount).map { _ in
            LoggedSet(
                id: UUID(),
                weight: 100,
                reps: 5,
                restTime: 90,
                timestamp: stamp,
                setType: .working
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
            startTime: startTime ?? stamp.addingTimeInterval(-3600),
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

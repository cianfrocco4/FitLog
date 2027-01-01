//
//  WeeklyRecapEngineTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct WeeklyRecapEngineTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    /// Sunday 27 Dec 2026, 19:00 UTC. ISO week 2026-W52 (Mon 21–Sun 27).
    private var sundayEvening: Date { date(2026, 12, 27, 19) }

    @Test func aggregatesSessionsVolumeDeltaPRsAndTopMuscles() {
        let bench = exercise(name: "Bench Press", muscles: [.chest, .triceps])
        let squat = exercise(name: "Back Squat", muscles: [.quads, .glutes])
        let prior = session(
            exercise: bench,
            sets: [workingSet(weight: 175, reps: 5, at: date(2026, 12, 16, 18))],
            endedAt: date(2026, 12, 16, 18)
        )
        let benchWeek = session(
            exercise: bench,
            sets: [workingSet(weight: 185, reps: 5, at: date(2026, 12, 22, 18))],
            endedAt: date(2026, 12, 22, 18)
        )
        let squatWeek = session(
            exercise: squat,
            sets: [workingSet(weight: 225, reps: 5, at: date(2026, 12, 24, 18))],
            endedAt: date(2026, 12, 24, 18)
        )

        let recap = WeeklyRecapEngine.recap(
            for: input(
                sessions: [prior, benchWeek, squatWeek],
                plannedSessions: 4,
                plannedHistoryComplete: true,
                muscles: [
                    bench.id: ["Chest", "Triceps"],
                    squat.id: ["Quads", "Glutes"]
                ],
                dayStreak: 6
            )
        )

        #expect(recap.weekKey == "2026-W52")
        #expect(recap.sessionsCompleted == 2)
        #expect(recap.sessionsPlanned == 4)
        #expect(recap.sessionsLine.contains("2 of 4"))
        #expect(recap.volumeLbRep == (185 * 5) + (225 * 5))
        #expect(recap.volumePriorWeekLbRep == 175 * 5)
        #expect(recap.volumeDeltaFraction != nil)
        #expect(recap.prCount == 1)
        #expect(recap.prHighlight?.contains("Bench Press") == true)
        #expect(recap.topMuscles.map(\.name).contains("Quads"))
        #expect(recap.dayStreak == 6)
        #expect(recap.consistencyLockActive == false)
    }

    @Test func omitsPlannedCountWhenPlanHistoryIsIncomplete() {
        let recap = WeeklyRecapEngine.recap(
            for: input(
                sessions: [
                    session(
                        exercise: exercise(name: "Bench Press", muscles: [.chest]),
                        sets: [workingSet(weight: 135, reps: 8, at: date(2026, 12, 22, 18))],
                        endedAt: date(2026, 12, 22, 18)
                    )
                ],
                plannedSessions: 5,
                plannedHistoryComplete: false
            )
        )
        #expect(recap.sessionsPlanned == nil)
        #expect(recap.citesPlannedSessions == false)
        #expect(!recap.sessionsLine.contains(" of "))
        #expect(recap.sessionsLine == "1 session")
    }

    @Test func emptyWeek_reportsZerosWithoutInventingASchedule() {
        let recap = WeeklyRecapEngine.recap(
            for: input(sessions: [], plannedSessions: nil, plannedHistoryComplete: false)
        )
        #expect(recap.isEmptyWeek)
        #expect(recap.sessionsCompleted == 0)
        #expect(recap.sessionsPlanned == nil)
        #expect(recap.volumeLbRep == 0)
        #expect(recap.prCount == 0)
        #expect(recap.topMuscles.isEmpty)
        #expect(recap.sessionsLine == "0 sessions")
        #expect(recap.volumeLine.localizedCaseInsensitiveContains("no volume"))
    }

    @Test func consistencyLockWeek_usesZeroGuiltFraming() {
        let lock = ConsistencyLockWindow(
            startDate: date(2026, 12, 21, 8),
            reason: .travel,
            calendar: calendar
        )
        let recap = WeeklyRecapEngine.recap(
            for: input(
                sessions: [],
                plannedSessions: 4,
                plannedHistoryComplete: true,
                dayStreak: 9,
                locks: [lock]
            )
        )
        #expect(recap.consistencyLockActive)
        #expect(recap.headline.localizedCaseInsensitiveContains("pause"))
        #expect(recap.sessionsLine.localizedCaseInsensitiveContains("paused"))
        #expect(!recap.sessionsLine.localizedCaseInsensitiveContains("missed"))
        #expect(!recap.sessionsLine.contains(" of 4"))
        #expect(recap.consistencyLine?.localizedCaseInsensitiveContains("Travel") == true)
        #expect(recap.consistencyLine?.localizedCaseInsensitiveContains("no missed-session") == true)
        #expect(recap.streakLine.localizedCaseInsensitiveContains("Consistency Lock"))
    }

    @Test func snapshotBuilder_requiresCompleteFrozenPlanHistory() {
        let workoutId = UUID()
        var incomplete = TrainingProgramState.empty(anchorDayKey: "2026-12-21")
        incomplete.cycleEntries = [.workout(workoutId)]
        incomplete.frozenCalendarDays = [
            "2026-12-21": FrozenPlanDay(kind: .workout, workoutRef: .workout(workoutId))
        ]
        let incompletePlan = WeeklyRecapSnapshotBuilder.plannedHistory(
            program: incomplete,
            weekContaining: sundayEvening,
            now: sundayEvening,
            calendar: WeeklyRecapAvailability.isoCalendar(from: calendar)
        )
        #expect(incompletePlan.isComplete == false)
        #expect(incompletePlan.count == nil)

        var complete = incomplete
        let iso = WeeklyRecapAvailability.isoCalendar(from: calendar)
        let interval = iso.dateInterval(of: .weekOfYear, for: sundayEvening)!
        var day = interval.start
        var frozen: [String: FrozenPlanDay] = [:]
        var workoutDays = 0
        while day < interval.end {
            let key = TrainingProgramState.dayKey(for: day, calendar: iso)
            if workoutDays < 3 {
                frozen[key] = FrozenPlanDay(kind: .workout, workoutRef: .workout(workoutId))
                workoutDays += 1
            } else {
                frozen[key] = FrozenPlanDay(kind: .rest)
            }
            day = iso.date(byAdding: .day, value: 1, to: day) ?? interval.end
        }
        complete.frozenCalendarDays = frozen
        let completePlan = WeeklyRecapSnapshotBuilder.plannedHistory(
            program: complete,
            weekContaining: sundayEvening,
            now: sundayEvening,
            calendar: iso
        )
        #expect(completePlan.isComplete)
        #expect(completePlan.count == 3)
    }

    @Test func completeRestPlan_doesNotCiteZeroPlannedInCopy() {
        #expect(
            WeeklyRecapEngine.citedPlannedCount(
                plannedSessions: 0,
                plannedHistoryComplete: true
            ) == 0
        )
        let recap = WeeklyRecapEngine.recap(
            for: input(sessions: [], plannedSessions: 0, plannedHistoryComplete: true)
        )
        #expect(recap.sessionsPlanned == 0)
        #expect(recap.citesPlannedSessions == false)
        #expect(recap.sessionsLine == "0 sessions")
        #expect(!recap.sessionsLine.contains(" of "))
    }

    @Test func sessionsInWeek_withoutPlan_neverShowsOfZeroPlanned() {
        let recap = WeeklyRecapEngine.recap(
            for: input(
                sessions: [
                    session(
                        exercise: exercise(name: "Bench Press", muscles: [.chest]),
                        sets: [workingSet(weight: 135, reps: 8, at: date(2026, 12, 22, 18))],
                        endedAt: date(2026, 12, 22, 18)
                    ),
                    session(
                        exercise: exercise(name: "Row", muscles: [.lats]),
                        sets: [workingSet(weight: 135, reps: 8, at: date(2026, 12, 24, 18))],
                        endedAt: date(2026, 12, 24, 18)
                    ),
                    session(
                        exercise: exercise(name: "Squat", muscles: [.quads]),
                        sets: [workingSet(weight: 225, reps: 5, at: date(2026, 12, 26, 18))],
                        endedAt: date(2026, 12, 26, 18)
                    )
                ],
                plannedSessions: 0,
                plannedHistoryComplete: true
            )
        )
        #expect(recap.sessionsLine == "3 sessions")
    }

    @Test func plannedHistory_liveResolveCountsSundayAssignment() {
        let workoutId = UUID()
        var program = TrainingProgramState.empty(anchorDayKey: "2026-12-21")
        program.cycleEntries = [.workout(workoutId)]
        let iso = WeeklyRecapAvailability.isoCalendar(from: calendar)
        let interval = iso.dateInterval(of: .weekOfYear, for: sundayEvening)!
        var day = interval.start
        var frozen: [String: FrozenPlanDay] = [:]
        while day < interval.end {
            let key = TrainingProgramState.dayKey(for: day, calendar: calendar)
            if calendar.isDate(day, inSameDayAs: sundayEvening) {
                break
            }
            frozen[key] = FrozenPlanDay(kind: .rest)
            day = iso.date(byAdding: .day, value: 1, to: day) ?? interval.end
        }
        program.frozenCalendarDays = frozen
        let resolved = WeeklyRecapSnapshotBuilder.plannedHistory(
            program: program,
            weekContaining: sundayEvening,
            now: sundayEvening,
            calendar: calendar,
            hasDynamicProgram: true,
            liveResolve: { _ in .workout(.workout(workoutId)) }
        )
        #expect(resolved.isComplete)
        #expect(resolved.count == 1)
    }

    @Test func snapshotBuilder_withoutPlan_neverInventsASchedule() {
        let plan = WeeklyRecapSnapshotBuilder.plannedHistory(
            program: .empty(anchorDayKey: "2026-12-21"),
            weekContaining: sundayEvening,
            now: sundayEvening,
            calendar: WeeklyRecapAvailability.isoCalendar(from: calendar)
        )
        #expect(plan.count == nil)
        #expect(plan.isComplete == false)
    }

    private func input(
        sessions: [WorkoutSession],
        plannedSessions: Int?,
        plannedHistoryComplete: Bool,
        muscles: [UUID: [String]] = [:],
        dayStreak: Int = 0,
        locks: [ConsistencyLockWindow] = []
    ) -> WeeklyRecapInput {
        WeeklyRecapInput(
            now: sundayEvening,
            calendar: calendar,
            weekContaining: sundayEvening,
            completedSessions: sessions,
            historySessions: sessions,
            plannedSessions: plannedSessions,
            plannedHistoryComplete: plannedHistoryComplete,
            musclesByExerciseID: muscles,
            dayStreak: dayStreak,
            consistencyLockWindows: locks,
            weightUnit: .pounds
        )
    }

    private func exercise(name: String, muscles: [MuscleGroup]) -> Exercise {
        Exercise(id: UUID(), name: name, description: "", targetedMuscles: muscles)
    }

    private func workingSet(weight: Double, reps: Int, at timestamp: Date) -> LoggedSet {
        LoggedSet(id: UUID(), weight: weight, reps: reps, restTime: 90, timestamp: timestamp, setType: .working)
    }

    private func session(exercise: Exercise, sets: [LoggedSet], endedAt: Date) -> WorkoutSession {
        let row = WorkoutExercise(id: UUID(), exercise: exercise)
        let workout = Workout(id: UUID(), name: exercise.name, exercises: [row])
        return WorkoutSession(
            id: UUID(),
            workout: workout,
            startTime: endedAt.addingTimeInterval(-3600),
            endTime: endedAt,
            exerciseLogs: [ExerciseLog(id: UUID(), workoutExercise: row, loggedSets: sets)]
        )
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int) -> Date {
        var components = DateComponents()
        components.calendar = calendar
        components.timeZone = TimeZone(secondsFromGMT: 0)
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        return components.date!
    }
}

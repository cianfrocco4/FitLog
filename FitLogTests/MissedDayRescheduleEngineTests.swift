//
//  MissedDayRescheduleEngineTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct MissedDayRescheduleEngineTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        calendar.firstWeekday = 2
        return calendar
    }()

    /// Wednesday 16 Dec 2026, noon UTC. Week is Mon 14 – Sun 20.
    private var now: Date {
        date(year: 2026, month: 12, day: 16, hour: 12)
    }

    @Test func completedDayIsNotMissed() {
        let fixture = pushPullLegsFixture()
        let monday = date(year: 2026, month: 12, day: 14, hour: 18)
        let session = completedSession(workout: fixture.push, end: monday)
        let missed = MissedDayRescheduleEngine.missedDays(
            program: fixture.program,
            completedSessions: [session],
            workoutsById: fixture.workoutsById,
            now: now,
            calendar: calendar
        )
        #expect(missed.isEmpty)
    }

    @Test func futureDayIsNotMissed() {
        let fixture = pushPullLegsFixture()
        let missed = MissedDayRescheduleEngine.missedDays(
            program: fixture.program,
            completedSessions: [],
            workoutsById: fixture.workoutsById,
            now: now,
            calendar: calendar
        )
        #expect(missed.map(\.dayKey) == ["2026-12-14"])
        #expect(!missed.contains { $0.dayKey == "2026-12-16" })
        #expect(!missed.contains { $0.dayKey == "2026-12-18" })
    }

    @Test func unfrozenPastDayIsNotInventedAsMissed() {
        var fixture = pushPullLegsFixture()
        fixture.program.frozenCalendarDays = [:]
        let missed = MissedDayRescheduleEngine.missedDays(
            program: fixture.program,
            completedSessions: [],
            workoutsById: fixture.workoutsById,
            now: now,
            calendar: calendar
        )
        #expect(missed.isEmpty)
        #expect(
            MissedDayRescheduleEngine.resolve(
                date: date(year: 2026, month: 12, day: 14, hour: 0),
                program: fixture.program,
                now: now,
                calendar: calendar
            ) == .unscheduled
        )
    }

    @Test func restDayIsNotMissed() {
        let fixture = pushPullLegsFixture()
        let missed = MissedDayRescheduleEngine.missedDays(
            program: fixture.program,
            completedSessions: [],
            workoutsById: fixture.workoutsById,
            now: now,
            calendar: calendar
        )
        #expect(!missed.contains { $0.dayKey == "2026-12-15" })
    }

    @Test func existingOverrideIsRespected() {
        var fixture = pushPullLegsFixture()
        fixture.program.dayOverrides["2026-12-14"] = ScheduleDayOverride(intent: .rest)
        let missed = MissedDayRescheduleEngine.missedDays(
            program: fixture.program,
            completedSessions: [],
            workoutsById: fixture.workoutsById,
            now: now,
            calendar: calendar
        )
        #expect(missed.isEmpty)

        fixture.program.dayOverrides["2026-12-15"] = ScheduleDayOverride(
            intent: .workout,
            planRef: .workout(fixture.pull.id)
        )
        let missedAfterMove = MissedDayRescheduleEngine.missedDays(
            program: fixture.program,
            completedSessions: [],
            workoutsById: fixture.workoutsById,
            now: now,
            calendar: calendar
        )
        #expect(missedAfterMove.map(\.dayKey) == ["2026-12-15"])
        #expect(missedAfterMove.first?.workoutName == "Pull Day")
    }

    @Test func shiftProposalMovesMissedWorkoutOntoOpenDay() {
        let fixture = pushPullLegsFixture()
        let proposals = MissedDayRescheduleEngine.proposals(
            program: fixture.program,
            completedSessions: [],
            workoutsById: fixture.workoutsById,
            exercisesById: fixture.exercisesById,
            now: now,
            calendar: calendar
        )
        let shift = proposals.first { $0.kind == .shiftToOpenDay }
        #expect(shift != nil)
        #expect(shift?.diffs.contains { $0.dayKey == "2026-12-14" && $0.after == .rest } == true)
        let moved = shift?.diffs.first { $0.after.planRef == .workout(fixture.push.id) }
        #expect(moved != nil)
        #expect(moved?.dayKey != "2026-12-14")
        #expect(shift?.diffs.allSatisfy { $0.before != $0.after } == true)
    }

    @Test func shiftPrefersOpenDayThatAvoidsBackToBackMuscleCollision() {
        var fixture = collisionFixture()
        // Today is Thursday 17 Dec. Missed Wednesday Push. Open days: Thu, Sat, Sun.
        // Friday is Push, so Thursday and Saturday sit next to Push. Sunday avoids the stack.
        let thursday = date(year: 2026, month: 12, day: 17, hour: 12)
        let proposals = MissedDayRescheduleEngine.proposals(
            program: fixture.program,
            completedSessions: [
                completedSession(workout: fixture.push, end: date(year: 2026, month: 12, day: 14, hour: 18)),
                completedSession(workout: fixture.pull, end: date(year: 2026, month: 12, day: 15, hour: 18)),
            ],
            workoutsById: fixture.workoutsById,
            exercisesById: fixture.exercisesById,
            now: thursday,
            calendar: calendar
        )
        let shift = proposals.first { $0.kind == .shiftToOpenDay }
        let destination = shift?.diffs.first { $0.after.planRef == .workout(fixture.push.id) }?.dayKey
        #expect(destination == "2026-12-20")
    }

    @Test func partialShiftMovesWhatOpenDaysAllow() {
        var fixture = pushPullLegsFixture()
        fixture.program.frozenCalendarDays["2026-12-15"] = FrozenPlanDay(
            kind: .workout,
            workoutRef: .workout(fixture.pull.id)
        )
        fixture.program.dayOverrides = [
            "2026-12-16": ScheduleDayOverride(intent: .workout, planRef: .workout(fixture.legs.id)),
            "2026-12-17": ScheduleDayOverride(intent: .rest),
            "2026-12-18": ScheduleDayOverride(intent: .workout, planRef: .workout(fixture.push.id)),
            "2026-12-19": ScheduleDayOverride(intent: .workout, planRef: .workout(fixture.pull.id)),
            "2026-12-20": ScheduleDayOverride(intent: .workout, planRef: .workout(fixture.legs.id)),
        ]
        let proposals = MissedDayRescheduleEngine.proposals(
            program: fixture.program,
            completedSessions: [],
            workoutsById: fixture.workoutsById,
            exercisesById: fixture.exercisesById,
            now: now,
            calendar: calendar
        )
        let shift = proposals.first { $0.kind == .shiftToOpenDay }
        #expect(shift != nil)
        #expect(shift?.missedDays.count == 1)
        #expect(shift?.diffs.contains { $0.after == .rest } == true)
        #expect(shift?.diffs.contains { $0.dayKey == "2026-12-17" } == true)
    }

    @Test func partialShiftStillAvoidsRemainingMissedNeighbor() {
        var fixture = pushPullLegsFixture()
        fixture.program.frozenCalendarDays = [
            "2026-12-14": FrozenPlanDay(kind: .workout, workoutRef: .workout(fixture.push.id)),
            "2026-12-15": FrozenPlanDay(kind: .workout, workoutRef: .workout(fixture.pull.id)),
            "2026-12-16": FrozenPlanDay(kind: .workout, workoutRef: .workout(fixture.push.id)),
        ]
        fixture.program.dayOverrides = [
            "2026-12-17": ScheduleDayOverride(intent: .rest),
            "2026-12-18": ScheduleDayOverride(intent: .workout, planRef: .workout(fixture.legs.id)),
            "2026-12-19": ScheduleDayOverride(intent: .workout, planRef: .workout(fixture.pull.id)),
            "2026-12-20": ScheduleDayOverride(intent: .workout, planRef: .workout(fixture.legs.id)),
        ]
        let thursday = date(year: 2026, month: 12, day: 17, hour: 12)
        let proposals = MissedDayRescheduleEngine.proposals(
            program: fixture.program,
            completedSessions: [
                completedSession(workout: fixture.pull, end: date(year: 2026, month: 12, day: 15, hour: 18)),
            ],
            workoutsById: fixture.workoutsById,
            exercisesById: fixture.exercisesById,
            now: thursday,
            calendar: calendar
        )
        let shift = proposals.first { $0.kind == .shiftToOpenDay }
        #expect(shift?.missedDays.map(\.dayKey) == ["2026-12-14"])
        #expect(shift?.diffs.contains { $0.dayKey == "2026-12-16" } == false)
        let destination = shift?.diffs.first {
            $0.dayKey == "2026-12-17" && $0.after.planRef == .workout(fixture.push.id)
        }?.dayKey
        #expect(destination == "2026-12-17")
    }

    @Test func fullShiftIgnoresLaterMissesThatWillAlsoVacate() {
        var fixture = pushPullLegsFixture()
        fixture.program.frozenCalendarDays = [
            "2026-12-14": FrozenPlanDay(kind: .workout, workoutRef: .workout(fixture.push.id)),
            "2026-12-15": FrozenPlanDay(kind: .workout, workoutRef: .workout(fixture.pull.id)),
            "2026-12-16": FrozenPlanDay(kind: .workout, workoutRef: .workout(fixture.push.id)),
        ]
        fixture.program.dayOverrides = [
            "2026-12-17": ScheduleDayOverride(intent: .rest),
            "2026-12-18": ScheduleDayOverride(intent: .workout, planRef: .workout(fixture.legs.id)),
            "2026-12-19": ScheduleDayOverride(intent: .rest),
            "2026-12-20": ScheduleDayOverride(intent: .workout, planRef: .workout(fixture.pull.id)),
        ]
        let thursday = date(year: 2026, month: 12, day: 17, hour: 12)
        let proposals = MissedDayRescheduleEngine.proposals(
            program: fixture.program,
            completedSessions: [
                completedSession(workout: fixture.pull, end: date(year: 2026, month: 12, day: 15, hour: 18)),
            ],
            workoutsById: fixture.workoutsById,
            exercisesById: fixture.exercisesById,
            now: thursday,
            calendar: calendar
        )
        let shift = proposals.first { $0.kind == .shiftToOpenDay }
        #expect(Set(shift?.missedDays.map(\.dayKey) ?? []) == ["2026-12-14", "2026-12-16"])
        let mondayDestination = shift?.diffs.first {
            $0.before == .rest && $0.after.planRef == .workout(fixture.push.id) && $0.dayKey == "2026-12-17"
        }
        #expect(mondayDestination != nil)
    }

    @Test func fullyBookedWeekReturnsSwapOrNoOpWithoutCrashing() {
        let fixture = fullyBookedFixture()
        let proposals = MissedDayRescheduleEngine.proposals(
            program: fixture.program,
            completedSessions: [],
            workoutsById: fixture.workoutsById,
            exercisesById: fixture.exercisesById,
            now: now,
            calendar: calendar
        )
        #expect(!proposals.isEmpty)
        #expect(proposals.contains { $0.kind == .swapWithFresherDay || $0.kind == .noOp || $0.kind == .pushForward })
        if let swap = proposals.first(where: { $0.kind == .swapWithFresherDay }) {
            #expect(!swap.diffs.isEmpty)
        }
        if let noOp = proposals.first(where: { $0.kind == .noOp }) {
            #expect(noOp.diffs.isEmpty)
            #expect(noOp.overridePatch.isEmpty)
        }
        if let swap = proposals.first(where: { $0.kind == .swapWithFresherDay }) {
            let movedKeys = Set(swap.missedDays.map(\.dayKey))
            #expect(movedKeys == ["2026-12-14", "2026-12-15"])
            #expect(swap.diffs.contains { $0.dayKey == "2026-12-14" && $0.after == .rest })
            #expect(swap.diffs.contains { $0.dayKey == "2026-12-15" && $0.after == .rest })
        }
    }

    @Test func beforeAfterDiffOmitsUnchangedDays() {
        let fixture = pushPullLegsFixture()
        guard let shift = MissedDayRescheduleEngine.proposals(
            program: fixture.program,
            completedSessions: [],
            workoutsById: fixture.workoutsById,
            exercisesById: fixture.exercisesById,
            now: now,
            calendar: calendar
        ).first(where: { $0.kind == .shiftToOpenDay }) else {
            Issue.record("Expected a shift proposal")
            return
        }

        #expect(shift.diffs.count == 2)
        #expect(Set(shift.diffs.map(\.dayKey)).isSubset(of: ["2026-12-14", "2026-12-15", "2026-12-16", "2026-12-17", "2026-12-18", "2026-12-19", "2026-12-20"]))
        #expect(!shift.diffs.contains { $0.dayKey == "2026-12-16" })
        #expect(!shift.diffs.contains { $0.dayKey == "2026-12-18" })
        for diff in shift.diffs {
            #expect(diff.summary.contains("→"))
            #expect(diff.summary.contains(diff.before.displayName))
            #expect(diff.summary.contains(diff.after.displayName))
        }
    }

    @Test func undoRoundTripRestoresEmptyPriorOverrides() {
        let fixture = pushPullLegsFixture()
        #expect(fixture.program.dayOverrides.isEmpty)
        guard let shift = MissedDayRescheduleEngine.recommendedProposal(
            program: fixture.program,
            completedSessions: [],
            workoutsById: fixture.workoutsById,
            exercisesById: fixture.exercisesById,
            now: now,
            calendar: calendar
        ) else {
            Issue.record("Expected a recommended proposal")
            return
        }

        let applied = MissedDayRescheduleEngine.applying(proposal: shift, to: fixture.program)
        #expect(applied.program.dayOverrides != fixture.program.dayOverrides)
        let undone = MissedDayRescheduleEngine.undoing(token: applied.undoToken, program: applied.program)
        #expect(undone.dayOverrides == fixture.program.dayOverrides)
        let undoneAgain = MissedDayRescheduleEngine.undoing(token: applied.undoToken, program: undone)
        #expect(undoneAgain.dayOverrides == fixture.program.dayOverrides)
    }

    @Test func undoRoundTripRestoresExistingOverridesOnTouchedAndUntouchedDates() {
        var fixture = pushPullLegsFixture()
        let untouched = ScheduleDayOverride(intent: .rest)
        let priorMonday = ScheduleDayOverride(intent: .workout, planRef: .workout(fixture.legs.id))
        fixture.program.dayOverrides["2026-12-14"] = priorMonday
        fixture.program.dayOverrides["2026-12-19"] = untouched

        guard let shift = MissedDayRescheduleEngine.recommendedProposal(
            program: fixture.program,
            completedSessions: [],
            workoutsById: fixture.workoutsById,
            exercisesById: fixture.exercisesById,
            now: now,
            calendar: calendar
        ) else {
            Issue.record("Expected a recommended proposal")
            return
        }

        let applied = MissedDayRescheduleEngine.apply(proposal: shift, to: fixture.program.dayOverrides)
        #expect(applied.dayOverrides["2026-12-19"] == untouched)
        let restored = MissedDayRescheduleEngine.undo(token: applied.undoToken, dayOverrides: applied.dayOverrides)
        #expect(restored == fixture.program.dayOverrides)
        #expect(restored["2026-12-14"] == priorMonday)
        #expect(restored["2026-12-19"] == untouched)
        #expect(applied.undoToken.touchedDayKeys.allSatisfy { key in
            restored[key] == fixture.program.dayOverrides[key]
        })
    }

    // MARK: - Fixtures

    private struct Fixture {
        var program: TrainingProgramState
        var push: Workout
        var pull: Workout
        var legs: Workout
        var workoutsById: [UUID: Workout]
        var exercisesById: [UUID: Exercise]
    }

    private func pushPullLegsFixture() -> Fixture {
        let bench = Exercise(
            id: UUID(),
            name: "Barbell Bench Press",
            description: "",
            targetedMuscles: [.chest, .frontDelts, .triceps],
            exerciseRole: .compound
        )
        let row = Exercise(
            id: UUID(),
            name: "Barbell Row",
            description: "",
            targetedMuscles: [.lats, .biceps],
            exerciseRole: .compound
        )
        let squat = Exercise(
            id: UUID(),
            name: "Barbell Back Squat",
            description: "",
            targetedMuscles: [.quads, .glutes],
            exerciseRole: .compound
        )
        let push = Workout(id: UUID(), name: "Push Day", exercises: [WorkoutExercise(id: UUID(), exercise: bench)])
        let pull = Workout(id: UUID(), name: "Pull Day", exercises: [WorkoutExercise(id: UUID(), exercise: row)])
        let legs = Workout(id: UUID(), name: "Legs Day", exercises: [WorkoutExercise(id: UUID(), exercise: squat)])
        let program = TrainingProgramState(
            cycleEntries: [.workout(push.id), .workout(pull.id), .workout(legs.id)],
            sessionsPerWeek: 3,
            preferredWeekdays: [2, 4, 6],
            anchorDayKey: "2026-12-14",
            cyclePhaseOffset: 0,
            skippedCycleTrainingDayKeys: [],
            dayOverrides: [:],
            weekOverrides: [:],
            frozenCalendarDays: [
                "2026-12-14": FrozenPlanDay(kind: .workout, workoutRef: .workout(push.id)),
                "2026-12-15": FrozenPlanDay(kind: .rest),
            ]
        )
        return Fixture(
            program: program,
            push: push,
            pull: pull,
            legs: legs,
            workoutsById: [push.id: push, pull.id: pull, legs.id: legs],
            exercisesById: [bench.id: bench, row.id: row, squat.id: squat]
        )
    }

    /// Mon Push, Tue Pull, Wed Push, Thu rest, Fri Push, Sat rest, Sun rest.
    private func collisionFixture() -> Fixture {
        var fixture = pushPullLegsFixture()
        fixture.program.sessionsPerWeek = 4
        fixture.program.preferredWeekdays = [2, 3, 4, 6]
        fixture.program.dayOverrides = [
            "2026-12-14": ScheduleDayOverride(intent: .workout, planRef: .workout(fixture.push.id)),
            "2026-12-15": ScheduleDayOverride(intent: .workout, planRef: .workout(fixture.pull.id)),
            "2026-12-16": ScheduleDayOverride(intent: .workout, planRef: .workout(fixture.push.id)),
            "2026-12-17": ScheduleDayOverride(intent: .rest),
            "2026-12-18": ScheduleDayOverride(intent: .workout, planRef: .workout(fixture.push.id)),
            "2026-12-19": ScheduleDayOverride(intent: .rest),
            "2026-12-20": ScheduleDayOverride(intent: .rest),
        ]
        return fixture
    }

    private func fullyBookedFixture() -> Fixture {
        var fixture = pushPullLegsFixture()
        fixture.program.sessionsPerWeek = 7
        fixture.program.preferredWeekdays = [1, 2, 3, 4, 5, 6, 7]
        let cycle = [fixture.push, fixture.pull, fixture.legs]
        var overrides: [String: ScheduleDayOverride] = [:]
        let keys = ["2026-12-14", "2026-12-15", "2026-12-16", "2026-12-17", "2026-12-18", "2026-12-19", "2026-12-20"]
        for (index, key) in keys.enumerated() {
            overrides[key] = ScheduleDayOverride(intent: .workout, planRef: .workout(cycle[index % 3].id))
        }
        fixture.program.dayOverrides = overrides
        return fixture
    }

    private func completedSession(workout: Workout, end: Date) -> WorkoutSession {
        WorkoutSession(
            id: UUID(),
            workout: workout,
            startTime: end.addingTimeInterval(-2_700),
            endTime: end,
            exerciseLogs: []
        )
    }

    private func date(year: Int, month: Int, day: Int, hour: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))
            ?? Date(timeIntervalSince1970: 0)
    }
}

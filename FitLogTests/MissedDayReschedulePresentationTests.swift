//
//  MissedDayReschedulePresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct MissedDayReschedulePresentationTests {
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

    @Test func promptHiddenWhenNothingWasMissed() {
        let prompt = MissedDayReschedulePresentation.prompt(missedDays: [], recommended: nil)
        #expect(prompt.isVisible == false)
        #expect(MissedDayReschedulePresentation.undoBanner(hasUndoToken: false).isVisible == false)
    }

    @Test func promptShowsMissedWorkoutAndRecommendedSummary() {
        let fixture = pushPullLegsFixture()
        let evaluation = MissedDayReschedulePresentation.evaluate(
            program: fixture.program,
            completedSessions: [],
            workouts: [fixture.push, fixture.pull, fixture.legs],
            exercises: Array(fixture.exercisesById.values),
            now: now,
            calendar: calendar
        )
        #expect(evaluation.missed.map(\.dayKey) == ["2026-12-14"])
        let prompt = MissedDayReschedulePresentation.prompt(
            missedDays: evaluation.missed,
            recommended: evaluation.recommended
        )
        #expect(prompt.isVisible == true)
        #expect(prompt.title == "Missed Push Day")
        #expect(!prompt.subtitle.isEmpty)
    }

    @Test func diffPresentationShowsBeforeAfterRowsAndApply() {
        let fixture = pushPullLegsFixture()
        guard let proposal = MissedDayRescheduleEngine.recommendedProposal(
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

        let diff = MissedDayReschedulePresentation.diff(from: proposal)
        #expect(diff.canApply == true)
        #expect(diff.applyTitle == "Apply")
        #expect(!diff.rows.isEmpty)
        #expect(diff.rows.allSatisfy { $0.summary.contains("→") })
        #expect(diff.rows.contains { $0.beforeName == "Push Day" && $0.afterName == "Rest" })
    }

    @Test func noOpProposalCannotApply() {
        let missed = MissedTrainingDay(
            dayKey: "2026-12-14",
            date: date(year: 2026, month: 12, day: 14, hour: 0),
            planRef: .workout(UUID()),
            workoutName: "Push Day"
        )
        let proposal = MissedDayRescheduleProposal(
            id: "noop-2026-12-14",
            kind: .noOp,
            missedDays: [missed],
            diffs: [],
            summary: "This week has no open day left to move the missed session onto.",
            overridePatch: [:]
        )
        let diff = MissedDayReschedulePresentation.diff(from: proposal)
        #expect(diff.canApply == false)
        #expect(diff.rows.isEmpty)
        #expect(diff.emptyMessage == proposal.summary)
    }

    @Test func applyThenUndoRestoresDayOverrides() {
        let fixture = pushPullLegsFixture()
        guard let proposal = MissedDayRescheduleEngine.recommendedProposal(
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

        let applied = MissedDayReschedulePresentation.applying(
            proposal: proposal,
            to: fixture.program.dayOverrides
        )
        #expect(applied.dayOverrides != fixture.program.dayOverrides)
        #expect(MissedDayReschedulePresentation.undoBanner(hasUndoToken: true).isVisible == true)
        #expect(MissedDayReschedulePresentation.undoBanner(hasUndoToken: true).undoTitle == "Undo")

        let restored = MissedDayReschedulePresentation.undoing(
            token: applied.undoToken,
            dayOverrides: applied.dayOverrides
        )
        #expect(restored == fixture.program.dayOverrides)
    }

    @Test func undoIsInvalidAfterALaterOverrideOnATouchedDay() {
        let fixture = pushPullLegsFixture()
        guard let proposal = MissedDayRescheduleEngine.recommendedProposal(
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
        let applied = MissedDayReschedulePresentation.applying(
            proposal: proposal,
            to: fixture.program.dayOverrides
        )
        let session = MissedDayReschedulePresentation.sessionUndo(
            applyResult: applied,
            priorFrozen: fixture.program.frozenCalendarDays,
            clearedSkipKeys: [],
            now: now,
            calendar: calendar
        )
        #expect(
            MissedDayReschedulePresentation.undoIsStillValid(
                session: session,
                currentOverrides: applied.dayOverrides
            )
        )

        var later = applied.dayOverrides
        let touched = session.token.touchedDayKeys.first ?? "2026-12-14"
        later[touched] = ScheduleDayOverride(intent: .workout, planRef: .workout(fixture.legs.id))
        #expect(
            MissedDayReschedulePresentation.undoIsStillValid(
                session: session,
                currentOverrides: later
            ) == false
        )
    }

    @Test func visibleScheduleOverlayKeepsDynamicOpenDaysOpen() {
        var fixture = pushPullLegsFixture()
        fixture.program.preferredWeekdays = [2, 3, 4, 5, 6]
        let visible: [String: ResolvedScheduleDay] = [
            "2026-12-14": .workout(.workout(fixture.push.id)),
            "2026-12-15": .rest,
            "2026-12-16": .rest,
            "2026-12-17": .unscheduled,
            "2026-12-18": .workout(.workout(fixture.legs.id)),
            "2026-12-19": .rest,
            "2026-12-20": .rest,
        ]
        let matched = MissedDayReschedulePresentation.programMatchingVisibleSchedule(
            program: fixture.program,
            visibleSchedule: visible,
            now: now,
            calendar: calendar
        )
        #expect(matched.dayOverrides["2026-12-16"]?.intent == .rest)
        #expect(matched.dayOverrides["2026-12-17"]?.intent == .rest)
        #expect(matched.frozenCalendarDays["2026-12-14"]?.workoutRef?.libraryWorkoutId == fixture.push.id)

        let evaluation = MissedDayReschedulePresentation.evaluate(
            program: fixture.program,
            completedSessions: [],
            workouts: [fixture.push, fixture.pull, fixture.legs],
            exercises: Array(fixture.exercisesById.values),
            now: now,
            calendar: calendar,
            visibleSchedule: visible
        )
        #expect(evaluation.missed.map(\.dayKey) == ["2026-12-14"])
        #expect(evaluation.recommended?.kind != .noOp)
    }

    @Test func remainingMissedPromptCanShowAlongsideUndo() {
        let missed = [
            MissedTrainingDay(
                dayKey: "2026-12-15",
                date: date(year: 2026, month: 12, day: 15, hour: 0),
                planRef: .workout(UUID()),
                workoutName: "Pull Day"
            )
        ]
        let prompt = MissedDayReschedulePresentation.prompt(missedDays: missed, recommended: nil)
        let undo = MissedDayReschedulePresentation.undoBanner(hasUndoToken: true)
        #expect(prompt.isVisible)
        #expect(undo.isVisible)
    }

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

    private func date(year: Int, month: Int, day: Int, hour: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))
            ?? Date(timeIntervalSince1970: 0)
    }
}

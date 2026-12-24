//
//  HomeVisibleScheduleResolverTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct HomeVisibleScheduleResolverTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2
        return calendar
    }

    @Test func unfrozenPastTrainingDay_resolvesFromLivePlanAfterAnchor() {
        let workoutID = UUID()
        let program = program(workoutID: workoutID, anchor: "2026-12-14")
        let monday = day(2026, 12, 21)
        let wednesday = day(2026, 12, 23)

        let resolved = HomeVisibleScheduleResolver.resolve(
            date: monday,
            now: wednesday,
            calendar: calendar,
            program: program,
            dynamicProgram: nil
        )

        #expect(resolved == .workout(.workout(workoutID)))
    }

    @Test func frozenPastDay_keepsSnapshotInsteadOfLivePlan() {
        let workoutID = UUID()
        var program = program(workoutID: workoutID, anchor: "2026-12-14")
        program.frozenCalendarDays["2026-12-21"] = FrozenPlanDay(kind: .rest)

        let resolved = HomeVisibleScheduleResolver.resolve(
            date: day(2026, 12, 21),
            now: day(2026, 12, 23),
            calendar: calendar,
            program: program,
            dynamicProgram: nil
        )

        #expect(resolved == .rest)
    }

    @Test func pastOverride_winsOverLivePlan() {
        let plannedID = UUID()
        let overrideID = UUID()
        var program = program(workoutID: plannedID, anchor: "2026-12-14")
        program.dayOverrides["2026-12-21"] = ScheduleDayOverride(
            intent: .workout,
            planRef: .workout(overrideID)
        )

        let resolved = HomeVisibleScheduleResolver.resolve(
            date: day(2026, 12, 21),
            now: day(2026, 12, 23),
            calendar: calendar,
            program: program,
            dynamicProgram: nil
        )

        #expect(resolved == .workout(.workout(overrideID)))
    }

    @Test func pastDayBeforeAnchor_staysUnscheduled() {
        let program = program(workoutID: UUID(), anchor: "2026-12-23")
        let resolved = HomeVisibleScheduleResolver.resolve(
            date: day(2026, 12, 21),
            now: day(2026, 12, 23),
            calendar: calendar,
            program: program,
            dynamicProgram: nil
        )
        #expect(resolved == .unscheduled)
    }

    @Test func emptyProgram_doesNotInventPastPlannedDays() {
        let program = TrainingProgramState.empty(anchorDayKey: "2026-12-14")
        let resolved = HomeVisibleScheduleResolver.resolve(
            date: day(2026, 12, 21),
            now: day(2026, 12, 23),
            calendar: calendar,
            program: program,
            dynamicProgram: nil
        )
        #expect(resolved == .unscheduled)
    }

    @Test func unfrozenMissedDays_reachConsistencyLockPromptThreshold() {
        let workoutID = UUID()
        let program = program(workoutID: workoutID, anchor: "2026-12-14")
        let now = day(2026, 12, 23)
        let snapshots = ConsistencyLockPromptPolicy.lookbackSnapshots(
            now: now,
            calendar: calendar,
            schedule: { date in
                HomeVisibleScheduleResolver.resolve(
                    date: date,
                    now: now,
                    calendar: self.calendar,
                    program: program,
                    dynamicProgram: nil
                )
            },
            completedSessionDates: [],
            pausedDays: []
        )
        let missed = ConsistencyLockPromptPolicy.missedPlannedDayKeys(
            days: snapshots,
            now: now,
            calendar: calendar
        )
        #expect(missed.contains("2026-12-21"))
        #expect(missed.contains("2026-12-22"))
        #expect(
            ConsistencyLockPromptPolicy.shouldShowPrompt(
                missedDayKeys: missed,
                isLockActive: false,
                dismissedDayKeys: nil
            )
        )
    }

    private func program(workoutID: UUID, anchor: String) -> TrainingProgramState {
        TrainingProgramState(
            cycleEntries: [.workout(workoutID)],
            sessionsPerWeek: 5,
            preferredWeekdays: [2, 3, 4, 5, 6],
            anchorDayKey: anchor,
            cyclePhaseOffset: 0,
            skippedCycleTrainingDayKeys: [],
            dayOverrides: [:],
            weekOverrides: [:],
            frozenCalendarDays: [:]
        )
    }

    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? Date()
    }
}

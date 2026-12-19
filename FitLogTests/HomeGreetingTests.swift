//
//  HomeGreetingTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct HomeGreetingTests {

    @Test func plannedDayUsesScheduledNameWhenNotYetLogged() {
        let line = HomeGreeting.contextualSubtitle(
            plan: .workout(WorkoutPlanRef.workout(UUID())),
            weekGlance: nil,
            scheduledWorkoutName: "Push A"
        )
        #expect(line == "Push A is on the schedule today.")
    }

    @Test func plannedDayPrefersAlreadyLoggedCopy() {
        let line = HomeGreeting.contextualSubtitle(
            plan: .workout(WorkoutPlanRef.workout(UUID())),
            weekGlance: nil,
            scheduledWorkoutName: "Push A",
            trainedTodayWorkoutName: "Push A"
        )
        #expect(line == "You already logged Push A today.")
    }

    @Test func unscheduledDaySaysAlreadyTrainedInsteadOfStartPrompt() {
        let line = HomeGreeting.contextualSubtitle(
            plan: .unscheduled,
            weekGlance: glance(completed: 2),
            scheduledWorkoutName: nil,
            trainedTodayWorkoutName: "Push A"
        )
        #expect(line == "You already logged Push A today · 2 workouts this week.")
    }

    @Test func unscheduledIdleCopyIsUnchanged() {
        let line = HomeGreeting.contextualSubtitle(
            plan: .unscheduled,
            weekGlance: nil,
            scheduledWorkoutName: nil
        )
        #expect(line == "Nothing scheduled — pick a workout below or set your split in Plan.")
    }

    @Test func restDayStaysQuietWhenNothingWasLogged() {
        let line = HomeGreeting.contextualSubtitle(
            plan: .rest,
            weekGlance: nil,
            scheduledWorkoutName: nil
        )
        #expect(line == "Rest day — recovery is part of the program.")
    }

    @Test func restDayAcknowledgesALoggedSessionWithoutInventingAStart() {
        let line = HomeGreeting.contextualSubtitle(
            plan: .rest,
            weekGlance: glance(completed: 1),
            scheduledWorkoutName: nil,
            trainedTodayWorkoutName: "Zone 2 · 45 min"
        )
        #expect(line == "Rest day — you already logged Zone 2 · 45 min today.")
    }

    @Test func blankTrainedNameIsIgnored() {
        let line = HomeGreeting.contextualSubtitle(
            plan: .unscheduled,
            weekGlance: nil,
            scheduledWorkoutName: nil,
            trainedTodayWorkoutName: "   "
        )
        #expect(line == "Nothing scheduled — pick a workout below or set your split in Plan.")
    }

    @Test func firstNameUsesGivenNameOnly() {
        #expect(HomeGreeting.firstName(from: "Alex Rivera") == "Alex")
        #expect(HomeGreeting.firstName(from: "  ") == nil)
    }
}

private func glance(completed: Int) -> DataManager.WeekAtAGlance {
    DataManager.WeekAtAGlance(
        isoWeekKey: "2026-W51",
        days: [],
        completedCount: completed,
        weeklyGoal: 4
    )
}

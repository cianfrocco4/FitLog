//
//  HomeGreetingTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct HomeGreetingTests {
    @Test func unscheduledSubtitle_withoutCatchUp_doesNotRepeatNothingScheduledHeading() {
        let subtitle = HomeGreeting.contextualSubtitle(
            plan: .unscheduled,
            weekGlance: nil,
            scheduledWorkoutName: nil,
            hasCatchUpMakeup: false
        )
        #expect(subtitle.isEmpty)
        #expect(!subtitle.localizedCaseInsensitiveContains("Nothing scheduled"))
        #expect(HomeGreeting.showsUnscheduledEmptyHeading(plan: .unscheduled, hasCatchUpMakeup: false))
        #expect(HomeGreeting.unscheduledEmptyHeading() == "Nothing scheduled")
        #expect(HomeGreeting.unscheduledEmptyDetail().localizedCaseInsensitiveContains("Plan"))
    }

    @Test func unscheduledSubtitle_withCatchUp_statesNothingScheduledOnce() {
        let subtitle = HomeGreeting.contextualSubtitle(
            plan: .unscheduled,
            weekGlance: nil,
            scheduledWorkoutName: nil,
            hasCatchUpMakeup: true
        )
        #expect(subtitle == "Nothing scheduled today. Catch up on a missed workout below.")
        #expect(!HomeGreeting.showsUnscheduledEmptyHeading(plan: .unscheduled, hasCatchUpMakeup: true))
    }

    @Test func unscheduledSubtitle_withWeekGlance_keepsWeeklyCount() {
        let glance = DataManager.WeekAtAGlance(
            isoWeekKey: "2026-W51",
            days: [],
            completedCount: 2,
            weeklyGoal: 4
        )
        let withoutCatchUp = HomeGreeting.contextualSubtitle(
            plan: .unscheduled,
            weekGlance: glance,
            scheduledWorkoutName: nil,
            hasCatchUpMakeup: false
        )
        #expect(withoutCatchUp == "2 workouts this week.")

        let withCatchUp = HomeGreeting.contextualSubtitle(
            plan: .unscheduled,
            weekGlance: glance,
            scheduledWorkoutName: nil,
            hasCatchUpMakeup: true
        )
        #expect(withCatchUp == "Nothing scheduled today · 2 workouts this week. Catch up on a missed workout below.")
        #expect(!HomeGreeting.showsUnscheduledEmptyHeading(plan: .unscheduled, hasCatchUpMakeup: true))
    }

    @Test func restAndWorkoutSubtitles_ignoreCatchUpFlag() {
        #expect(
            HomeGreeting.contextualSubtitle(
                plan: .rest,
                weekGlance: nil,
                scheduledWorkoutName: nil,
                hasCatchUpMakeup: true
            ) == "Rest day — recovery is part of the program."
        )
        #expect(
            HomeGreeting.contextualSubtitle(
                plan: .workout(.workout(UUID())),
                weekGlance: nil,
                scheduledWorkoutName: "Upper Body C",
                hasCatchUpMakeup: true
            ) == "Upper Body C is on the schedule today."
        )
        #expect(!HomeGreeting.showsUnscheduledEmptyHeading(plan: .rest, hasCatchUpMakeup: false))
    }

    @Test func plannedDayUsesScheduledNameWhenNotYetLogged() {
        let line = HomeGreeting.contextualSubtitle(
            plan: .workout(.workout(UUID())),
            weekGlance: nil,
            scheduledWorkoutName: "Push A"
        )
        #expect(line == "Push A is on the schedule today.")
    }

    @Test func plannedDayPrefersAlreadyLoggedCopy() {
        let line = HomeGreeting.contextualSubtitle(
            plan: .workout(.workout(UUID())),
            weekGlance: nil,
            scheduledWorkoutName: "Push A",
            trainedTodayWorkoutName: "Push A"
        )
        #expect(line == "You already logged Push A today.")
    }

    @Test func unscheduledDaySaysAlreadyTrainedInsteadOfStartPrompt() {
        let glance = DataManager.WeekAtAGlance(
            isoWeekKey: "2026-W51",
            days: [],
            completedCount: 2,
            weeklyGoal: 4
        )
        let line = HomeGreeting.contextualSubtitle(
            plan: .unscheduled,
            weekGlance: glance,
            scheduledWorkoutName: nil,
            trainedTodayWorkoutName: "Push A"
        )
        #expect(line == "You already logged Push A today · 2 workouts this week.")
        #expect(
            HomeGreeting.showsUnscheduledEmptyHeading(
                plan: .unscheduled,
                hasCatchUpMakeup: false,
                trainedTodayWorkoutName: "Push A"
            )
        )
        #expect(HomeGreeting.unscheduledEmptyHeading(trainedToday: true) == "Already trained today")
        #expect(
            HomeGreeting.unscheduledEmptyDetail(trainedTodayWorkoutName: "Push A")
                .localizedCaseInsensitiveContains("Push A")
        )
    }

    @Test func alreadyTrainedHeadingWinsOverCatchUpHiddenHeading() {
        #expect(
            HomeGreeting.showsUnscheduledEmptyHeading(
                plan: .unscheduled,
                hasCatchUpMakeup: true,
                trainedTodayWorkoutName: "Push A"
            )
        )
        #expect(
            !HomeGreeting.showsUnscheduledEmptyHeading(
                plan: .unscheduled,
                hasCatchUpMakeup: true,
                trainedTodayWorkoutName: "   "
            )
        )
    }

    @Test func restDayAcknowledgesALoggedSessionWithoutInventingAStart() {
        let line = HomeGreeting.contextualSubtitle(
            plan: .rest,
            weekGlance: DataManager.WeekAtAGlance(
                isoWeekKey: "2026-W51",
                days: [],
                completedCount: 1,
                weeklyGoal: 4
            ),
            scheduledWorkoutName: nil,
            trainedTodayWorkoutName: "Zone 2 · 45 min"
        )
        #expect(line == "Rest day — you already logged Zone 2 · 45 min today.")
        #expect(
            HomeGreeting.restDayDetail(trainedTodayWorkoutName: "Zone 2 · 45 min")
                .localizedCaseInsensitiveContains("Zone 2")
        )
        #expect(
            HomeGreeting.restDayDetail(trainedTodayWorkoutName: nil)
                .localizedCaseInsensitiveContains("Recovery")
        )
    }

    @Test func blankTrainedNameIsIgnored() {
        let line = HomeGreeting.contextualSubtitle(
            plan: .unscheduled,
            weekGlance: nil,
            scheduledWorkoutName: nil,
            trainedTodayWorkoutName: "   "
        )
        #expect(line.isEmpty)
        #expect(!line.localizedCaseInsensitiveContains("already logged"))
        #expect(HomeGreeting.unscheduledEmptyHeading() == "Nothing scheduled")
    }

    @Test func firstNameUsesGivenNameOnly() {
        #expect(HomeGreeting.firstName(from: "Alex Rivera") == "Alex")
        #expect(HomeGreeting.firstName(from: "  ") == nil)
    }
}

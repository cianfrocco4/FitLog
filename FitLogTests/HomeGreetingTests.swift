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
}

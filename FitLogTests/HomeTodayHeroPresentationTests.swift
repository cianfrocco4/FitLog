//
//  HomeTodayHeroPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct HomeTodayHeroPresentationTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.locale = Locale(identifier: "en_US")
        return calendar
    }()

    private var december23: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 23))!
    }

    @Test func scheduledWorkout_usesEyebrowTitleAndSingleMetadataLine() {
        let presentation = HomeTodayHeroPresentation.make(
            date: december23,
            plan: .workout(name: "Lower A", isCompleted: false, isActive: false),
            workoutDetail: "6 exercises",
            durationSummary: "~48 min",
            readinessLine: "Ready to push",
            nextWorkoutName: "Upper B",
            calendar: calendar,
            locale: Locale(identifier: "en_US")
        )

        #expect(presentation.eyebrow == "TODAY · WED, DEC 23")
        #expect(presentation.title == "Lower A")
        #expect(presentation.metadataLine == "6 exercises · ~48 min · Ready to push")
        #expect(presentation.workoutMetadataLine == "6 exercises · ~48 min")
        #expect(presentation.readinessLine == "Ready to push")
        #expect(presentation.primaryActionTitle == "Start Lower A")
        #expect(presentation.overflow?.previewTitle == "Preview exercises")
        #expect(presentation.overflow?.swapTitle == "Swap to Upper B")
        #expect(presentation.overflow?.adjustTitle == "Adjust today's plan")
        #expect(!presentation.metadataLine.contains("is on the schedule today"))
        for duplicate in presentation.duplicatedHeadingCandidates {
            #expect(presentation.title != duplicate)
            #expect(presentation.eyebrow != duplicate)
        }
    }

    @Test func restDay_keepsSingleEyebrowTitleAndMetadataHierarchy() {
        let presentation = HomeTodayHeroPresentation.make(
            date: december23,
            plan: .rest,
            workoutDetail: nil,
            durationSummary: nil,
            readinessLine: "Recover",
            nextWorkoutName: nil,
            calendar: calendar,
            locale: Locale(identifier: "en_US")
        )

        #expect(presentation.eyebrow == "TODAY · WED, DEC 23")
        #expect(presentation.title == "Rest day")
        #expect(presentation.metadataLine == "Recovery is part of the program. · Recover")
        #expect(presentation.workoutMetadataLine == "Recovery is part of the program.")
        #expect(presentation.readinessLine == "Recover")
        #expect(presentation.primaryActionTitle == nil)
        #expect(presentation.overflow == nil)
        #expect(presentation.title != "Today")
    }

    @Test func unscheduledAndCompleted_doNotRepeatTodayHeadings() {
        let unscheduled = HomeTodayHeroPresentation.make(
            date: december23,
            plan: .unscheduled(hasCatchUpMakeup: false),
            workoutDetail: nil,
            durationSummary: nil,
            readinessLine: nil,
            nextWorkoutName: nil,
            calendar: calendar,
            locale: Locale(identifier: "en_US")
        )
        #expect(unscheduled.title == "Nothing scheduled")
        #expect(unscheduled.metadataLine.contains("Your workouts"))
        #expect(!unscheduled.metadataLine.contains("Start workout"))
        #expect(unscheduled.readinessLine == nil)
        #expect(unscheduled.workoutMetadataLine.contains("Your workouts"))

        let completed = HomeTodayHeroPresentation.make(
            date: december23,
            plan: .workout(name: "Lower A", isCompleted: true, isActive: false),
            workoutDetail: "6 exercises",
            durationSummary: "~48 min",
            readinessLine: "Ready",
            nextWorkoutName: "Upper B",
            calendar: calendar,
            locale: Locale(identifier: "en_US")
        )
        #expect(completed.title == "Lower A")
        #expect(completed.metadataLine.contains("Done today"))
        #expect(completed.primaryActionTitle == "Continue session")
        #expect(completed.overflow?.swapTitle == nil)
        #expect(completed.overflow?.adjustTitle == nil)
        #expect(completed.overflow?.previewTitle == "Preview exercises")
        #expect(completed.workoutMetadataLine.contains("Done today"))
        #expect(completed.readinessLine == "Ready")
    }

    @Test func missingWorkout_keepsPlanGuidanceOffTheReadinessControl() {
        let missing = HomeTodayHeroPresentation.make(
            date: december23,
            plan: .missingWorkout,
            workoutDetail: nil,
            durationSummary: nil,
            readinessLine: "Ready to push",
            nextWorkoutName: nil,
            calendar: calendar,
            locale: Locale(identifier: "en_US")
        )
        #expect(missing.workoutMetadataLine.contains("Update the split in Plan"))
        #expect(missing.readinessLine == nil)
        #expect(missing.metadataLine == missing.workoutMetadataLine)
    }

    @Test func genericStartTitle_fallsBackWhenWorkoutNameIsMissing() {
        #expect(HomeTodayHeroPresentation.startTitle(for: nil) == "Start workout")
        #expect(HomeTodayHeroPresentation.startTitle(for: "  ") == "Start workout")
        #expect(HomeTodayHeroPresentation.startTitle(for: "Lower A") == "Start Lower A")
    }

    @Test func unscheduledWithCatchUp_keepsHeroCopyAndDropsStandaloneOverflow() {
        let presentation = HomeTodayHeroPresentation.make(
            date: december23,
            plan: .unscheduled(hasCatchUpMakeup: true),
            workoutDetail: nil,
            durationSummary: nil,
            readinessLine: "Ready",
            nextWorkoutName: nil,
            calendar: calendar,
            locale: Locale(identifier: "en_US")
        )
        let chrome = HomeTodayHeroPresentation.chrome(
            plan: .unscheduled(hasCatchUpMakeup: true),
            hasCatchUpMakeup: true
        )

        #expect(presentation.title == "Nothing scheduled")
        #expect(presentation.metadataLine == "Catch up on a missed workout below. · Ready")
        #expect(presentation.overflow == nil)
        #expect(chrome.showsStandaloneOverflowRow == false)
        #expect(chrome.showsCatchUpCard)
        #expect(chrome.askCoachPlacement == .catchUpOverflowAndAddMenu)
        #expect(
            HomeTodayHeroPresentation.showsAskCoachInAddMenu(
                plan: .unscheduled(hasCatchUpMakeup: true),
                hasCatchUpMakeup: true
            )
        )
    }

    @Test func unscheduledWithoutCatchUp_neverShowsStandaloneOverflow() {
        let presentation = HomeTodayHeroPresentation.make(
            date: december23,
            plan: .unscheduled(hasCatchUpMakeup: false),
            workoutDetail: nil,
            durationSummary: nil,
            readinessLine: "Ready",
            nextWorkoutName: nil,
            calendar: calendar,
            locale: Locale(identifier: "en_US")
        )
        let chrome = HomeTodayHeroPresentation.chrome(
            plan: .unscheduled(hasCatchUpMakeup: false),
            hasCatchUpMakeup: false
        )

        #expect(presentation.title == "Nothing scheduled")
        #expect(presentation.overflow == nil)
        #expect(chrome.showsStandaloneOverflowRow == false)
        #expect(chrome.showsCatchUpCard == false)
        #expect(chrome.askCoachPlacement == .addMenu)
        #expect(
            HomeTodayHeroPresentation.showsStandaloneHeroOverflow(
                for: .unscheduled(hasCatchUpMakeup: false)
            ) == false
        )
    }

    @Test func restAndMissingWorkout_keepAskCoachOffAStandaloneOverflowRow() {
        #expect(HomeTodayHeroPresentation.showsStandaloneHeroOverflow(for: .rest) == false)
        #expect(HomeTodayHeroPresentation.showsStandaloneHeroOverflow(for: .missingWorkout) == false)
        #expect(
            HomeTodayHeroPresentation.chrome(plan: .rest, hasCatchUpMakeup: true).askCoachPlacement
                == .catchUpOverflowAndAddMenu
        )
        #expect(
            HomeTodayHeroPresentation.chrome(plan: .missingWorkout, hasCatchUpMakeup: false)
                .askCoachPlacement == .addMenu
        )
        #expect(
            HomeTodayHeroPresentation.chrome(
                plan: .workout(name: "Upper A", isCompleted: false, isActive: false),
                hasCatchUpMakeup: false
            ).askCoachPlacement == .workoutOverflow
        )
    }

    @Test func completedPlan_keepsContinueSessionForIdleResume() {
        let completed = HomeTodayHeroPresentation.make(
            date: december23,
            plan: .workout(name: "Lower A", isCompleted: true, isActive: false),
            workoutDetail: "6 exercises",
            durationSummary: nil,
            readinessLine: nil,
            nextWorkoutName: nil,
            calendar: calendar,
            locale: Locale(identifier: "en_US")
        )
        #expect(completed.primaryActionTitle == "Continue session")
        #expect(HomeTodayHeroPresentation.startTitle(for: "Lower A") == "Start Lower A")
    }
}

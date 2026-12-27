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
        #expect(presentation.metadataLine == "6 exercises · ~48 min")
        #expect(presentation.workoutMetadataLine == "6 exercises · ~48 min")
        #expect(presentation.readinessLine == "Ready to push")
        #expect(!presentation.metadataLine.contains("Ready to push"))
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
        #expect(presentation.metadataLine == "Recovery is part of the program.")
        #expect(presentation.workoutMetadataLine == "Recovery is part of the program.")
        #expect(presentation.readinessLine == "Recover")
        #expect(presentation.metadataLine == presentation.workoutMetadataLine)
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
        #expect(missing.readinessLine == "Ready to push")
        #expect(!missing.workoutMetadataLine.contains("Ready to push"))
        #expect(!missing.metadataLine.contains("Ready to push"))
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
        #expect(presentation.metadataLine == "Catch up on a missed workout below.")
        #expect(presentation.readinessLine == "Ready")
        #expect(presentation.overflow == nil)
        #expect(chrome.showsStandaloneOverflowRow == false)
        #expect(chrome.showsCatchUpCard)
        #expect(chrome.askCoachPlacement == .catchUpOverflow)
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
        #expect(chrome.askCoachPlacement == .coachTab)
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
                == .catchUpOverflow
        )
        #expect(
            HomeTodayHeroPresentation.chrome(plan: .missingWorkout, hasCatchUpMakeup: false)
                .askCoachPlacement == .coachTab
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

    @Test func readinessPill_formatsScoreAndFallsBackWithoutScore() {
        let measured = HomeReadinessHeroPillPresentation.make(
            score: ReadinessScore.uiTestMeasured(score: 60, dayKey: "2026-12-23"),
            isLoading: false,
            healthConnectState: .hidden
        )
        #expect(measured.label == "Moderate")
        #expect(measured.score == 60)
        #expect(measured.title == "Moderate · 60")
        #expect(measured.dotTier == .moderate)

        let moderate = HomeReadinessHeroPillPresentation(
            label: "Moderate",
            score: 60,
            dotTier: .moderate
        )
        #expect(moderate.title == "Moderate · 60")

        let ready = HomeReadinessHeroPillPresentation(
            label: "Ready to push",
            score: 84,
            dotTier: .ready
        )
        #expect(ready.title == "Ready to push · 84")

        let noScore = HomeReadinessHeroPillPresentation(
            label: "Moderate",
            score: nil,
            dotTier: .moderate
        )
        #expect(noScore.title == "Moderate")
        #expect(!noScore.title.contains("·"))

        let fallback = HomeReadinessHeroPillPresentation.make(
            score: nil,
            isLoading: false,
            healthConnectState: .hidden
        )
        #expect(fallback.title == "Readiness")
        #expect(fallback.score == nil)
        #expect(fallback.dotTier == .neutral)
    }

    @Test func readinessPill_mapsSemanticDotTiers() {
        #expect(HomeReadinessHeroDotTier.make(for: .optimal) == .ready)
        #expect(HomeReadinessHeroDotTier.make(for: .good) == .ready)
        #expect(HomeReadinessHeroDotTier.make(for: .moderate) == .moderate)
        #expect(HomeReadinessHeroDotTier.make(for: .low) == .recover)
    }

    @Test func readinessPill_matchesOnWorkoutAndRestDays() {
        let workout = HomeTodayHeroPresentation.make(
            date: december23,
            plan: .workout(name: "Lower A", isCompleted: false, isActive: false),
            workoutDetail: "6 exercises",
            durationSummary: "~48 min",
            readinessLine: "Moderate",
            nextWorkoutName: "Upper B",
            calendar: calendar,
            locale: Locale(identifier: "en_US")
        )
        let rest = HomeTodayHeroPresentation.make(
            date: december23,
            plan: .rest,
            workoutDetail: nil,
            durationSummary: nil,
            readinessLine: "Moderate",
            nextWorkoutName: nil,
            calendar: calendar,
            locale: Locale(identifier: "en_US")
        )
        let unscheduled = HomeTodayHeroPresentation.make(
            date: december23,
            plan: .unscheduled(hasCatchUpMakeup: false),
            workoutDetail: nil,
            durationSummary: nil,
            readinessLine: "Moderate",
            nextWorkoutName: nil,
            calendar: calendar,
            locale: Locale(identifier: "en_US")
        )

        #expect(workout.readinessLine == rest.readinessLine)
        #expect(rest.readinessLine == unscheduled.readinessLine)
        #expect(!workout.metadataLine.contains("Moderate"))
        #expect(!rest.metadataLine.contains("Moderate"))
        #expect(!unscheduled.metadataLine.contains("Moderate"))
        #expect(workout.metadataLine == workout.workoutMetadataLine)
        #expect(rest.metadataLine == rest.workoutMetadataLine)
        #expect(unscheduled.metadataLine == unscheduled.workoutMetadataLine)
    }

    @Test func adjustedForReadinessPill_primaryTextMeetsContrastOnAccentTint() {
        let lightPrimary = RGB(11, 15, 20)
        let darkPrimary = RGB(243, 246, 250)
        let lightAccent = RGB(2, 132, 199)
        let darkAccent = RGB(56, 189, 248)
        let lightCanvas = RGB(241, 244, 247)
        let lightCard = RGB(255, 255, 255)
        let darkCanvas = RGB(11, 15, 20)
        let darkCard = RGB(21, 27, 35)

        #expect(contrastRatio(lightPrimary, composite(lightAccent, over: lightCanvas, opacity: 0.14)) >= 4.5)
        #expect(contrastRatio(lightPrimary, composite(lightAccent, over: lightCard, opacity: 0.14)) >= 4.5)
        #expect(contrastRatio(darkPrimary, composite(darkAccent, over: darkCanvas, opacity: 0.14)) >= 4.5)
        #expect(contrastRatio(darkPrimary, composite(darkAccent, over: darkCard, opacity: 0.14)) >= 4.5)
    }
}

private struct RGB {
    let r: Double
    let g: Double
    let b: Double

    init(_ r: Double, _ g: Double, _ b: Double) {
        self.r = r / 255
        self.g = g / 255
        self.b = b / 255
    }
}

private func composite(_ foreground: RGB, over background: RGB, opacity: Double) -> RGB {
    RGB(
        (foreground.r * opacity + background.r * (1 - opacity)) * 255,
        (foreground.g * opacity + background.g * (1 - opacity)) * 255,
        (foreground.b * opacity + background.b * (1 - opacity)) * 255
    )
}

private func linearized(_ channel: Double) -> Double {
    channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
}

private func relativeLuminance(_ color: RGB) -> Double {
    0.2126 * linearized(color.r) + 0.7152 * linearized(color.g) + 0.0722 * linearized(color.b)
}

private func contrastRatio(_ first: RGB, _ second: RGB) -> Double {
    let lighter = max(relativeLuminance(first), relativeLuminance(second))
    let darker = min(relativeLuminance(first), relativeLuminance(second))
    return (lighter + 0.05) / (darker + 0.05)
}

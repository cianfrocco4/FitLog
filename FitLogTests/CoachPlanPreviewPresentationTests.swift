//
//  CoachPlanPreviewPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct CoachPlanPreviewPresentationTests {
    @Test func scheduleSummary_withoutWeekdays_usesSessionsPerWeek() {
        #expect(
            CoachPlanPreviewPresentation.scheduleSummary(sessions: 4, weekdays: [])
                == "4 days/week"
        )
        #expect(
            CoachPlanPreviewPresentation.scheduleSummary(sessions: 1, weekdays: [])
                == "1 day/week"
        )
    }

    @Test func scheduleSummary_withWeekdays_listsShortSymbols() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 1
        calendar.locale = Locale(identifier: "en_US")
        let summary = CoachPlanPreviewPresentation.scheduleSummary(
            sessions: 3,
            weekdays: [2, 4, 6],
            calendar: calendar
        )
        #expect(summary.hasPrefix("3 days · "))
        #expect(summary.contains("Mon"))
        #expect(summary.contains("Wed"))
        #expect(summary.contains("Fri"))
        #expect(!summary.contains(" T "))
    }

    @Test func scheduleSummary_distinguishesTuesdayThursdayAndWeekendDays() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 1
        calendar.locale = Locale(identifier: "en_US")
        let summary = CoachPlanPreviewPresentation.scheduleSummary(
            sessions: 4,
            weekdays: [3, 5, 7, 1],
            calendar: calendar
        )
        #expect(summary.contains("Tue"))
        #expect(summary.contains("Thu"))
        #expect(summary.contains("Sat"))
        #expect(summary.contains("Sun"))
    }

    @Test func primaryTopics_omitNameAndTrainingStyle() {
        #expect(CoachPlanPreviewPresentation.primaryTopics == [.split, .programLength, .cardio, .periodization])
        #expect(!CoachPlanPreviewPresentation.primaryTopics.contains(.programName))
        #expect(CoachPlanPreviewPresentation.trainingStyleTopics == [.intensity, .progression, .deload])
        #expect(CoachPlanPreviewPresentation.discussTitle == "Discuss with Coach")
        #expect(CoachPlanPreviewPresentation.buildTitle == "Build My Program")
        #expect(CoachPlanPreviewPresentation.customizeTitle == "Customize details")
    }

    @Test func currentValue_mapsBlueprintFields() {
        let blueprint = CoachRecommendationEngine.buildBlueprint(from: CoachIntakeSnapshot(
            primaryGoal: CoachGoalPick.buildMuscle.rawValue,
            experienceLevel: CoachExperiencePick.intermediate.rawValue,
            sessionsPerWeek: 4,
            sessionDurationMinutes: 60
        ))
        #expect(
            CoachPlanPreviewPresentation.currentValue(for: .split, blueprint: blueprint)
                == blueprint.splitPreference
        )
        #expect(
            CoachPlanPreviewPresentation.currentValue(for: .programLength, blueprint: blueprint)
                == "\(blueprint.totalWeeks) weeks"
        )
        #expect(
            CoachPlanPreviewPresentation.currentValue(for: .cardio, blueprint: blueprint)
                == CoachPlanPreviewPresentation.cardioCurrent(for: blueprint)
        )
        #expect(
            CoachPlanPreviewPresentation.options(for: .split, current: blueprint.splitPreference)
                .contains(blueprint.splitPreference)
        )
    }

    @Test func uniqueOptions_insertsUnknownCurrentValue() {
        let options = CoachPlanPreviewPresentation.uniqueOptions(
            ["Upper / Lower", "Full body"],
            including: "Custom split"
        )
        #expect(options.first == "Custom split")
        #expect(options.contains("Upper / Lower"))
    }
}

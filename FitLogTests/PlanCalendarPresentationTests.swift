//
//  PlanCalendarPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct PlanCalendarPresentationTests {
    @Test func programAction_isSingleClearTitle() {
        #expect(PlanCalendarPresentation.programActionTitle == ProgramBuilderCopy.planToolbarTitle)
        if ProgramBuilderUnifiedEntryFlag.isEnabled() {
            #expect(PlanCalendarPresentation.programActionTitle == "Build a program")
        } else {
            #expect(PlanCalendarPresentation.programActionTitle == "Program")
            #expect(!PlanCalendarPresentation.programActionHint.localizedCaseInsensitiveContains("build program"))
        }
    }

    @Test func calendarTip_keepsOriginalGuidanceWithoutInlineTipPrefix() {
        #expect(PlanCalendarPresentation.calendarTipParagraphs.count == 7)
        #expect(!PlanCalendarPresentation.calendarTipBody.hasPrefix("Tip:"))
        #expect(PlanCalendarPresentation.calendarTipBody.localizedCaseInsensitiveContains("this week"))
        #expect(PlanCalendarPresentation.calendarTipBody.localizedCaseInsensitiveContains("arrows"))
        #expect(PlanCalendarPresentation.calendarTipBody.localizedCaseInsensitiveContains("show month"))
        #expect(!PlanCalendarPresentation.calendarTipBody.localizedCaseInsensitiveContains("swipe"))
        #expect(PlanCalendarPresentation.calendarTipBody.localizedCaseInsensitiveContains("pull down to refresh"))
        #expect(PlanCalendarPresentation.calendarTipBody.localizedCaseInsensitiveContains("tap a day"))
        #expect(PlanCalendarPresentation.calendarTipBody.localizedCaseInsensitiveContains("drag a planned workout"))
        #expect(PlanCalendarPresentation.calendarTipBody.localizedCaseInsensitiveContains("long-press"))
        #expect(PlanCalendarPresentation.calendarTipBody.localizedCaseInsensitiveContains("missed planned workouts"))
    }

    @Test func rotationCopy_usesPlainLanguage() {
        #expect(PlanCalendarPresentation.rotationStartHeader == "Rotation start")
        #expect(PlanCalendarPresentation.cycleStartDayTitle == "Cycle start day")
        #expect(PlanCalendarPresentation.rotationStartButton == "Set as cycle start day")
        #expect(!PlanCalendarPresentation.containsRotationAnchorJargon(PlanCalendarPresentation.rotationStartExplanation))
        #expect(!PlanCalendarPresentation.containsRotationAnchorJargon(PlanCalendarPresentation.rotationStartHeader))
        #expect(PlanCalendarPresentation.containsRotationAnchorJargon("Sets this calendar day as the rotation anchor"))
    }
}

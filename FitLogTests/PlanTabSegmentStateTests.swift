//
//  PlanTabSegmentStateTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct PlanTabSegmentStateTests {
    @Test func initialState_defaultsToScheduleWithMonthDrawerCollapsed() {
        let state = PlanTabSegmentState.initial
        #expect(state.segment == .schedule)
        #expect(state.isMonthDrawerExpanded == false)
        #expect(state.showsSchedule)
        #expect(!state.showsProgramsAndRoutines)
        #expect(!state.showsMonthGrid)
        #expect(PlanTabSegment.schedule.title == "Schedule")
        #expect(PlanTabSegment.programsAndRoutines.title == "Programs & Routines")
    }

    @Test func selectingPrograms_hidesScheduleAndMonthGrid() {
        var state = PlanTabSegmentState.initial
        state.setMonthDrawerExpanded(true)
        #expect(state.showsMonthGrid)

        state.select(.programsAndRoutines)
        #expect(state.showsProgramsAndRoutines)
        #expect(!state.showsSchedule)
        #expect(!state.showsMonthGrid)
        #expect(state.isMonthDrawerExpanded)
    }

    @Test func monthDrawerToggle_expandsAndCollapsesOnSchedule() {
        var state = PlanTabSegmentState.initial
        state.toggleMonthDrawer()
        #expect(state.isMonthDrawerExpanded)
        #expect(state.showsMonthGrid)
        #expect(PlanSchedulePresentation.monthDrawerTitle(isExpanded: true) == "Hide month")

        state.toggleMonthDrawer()
        #expect(!state.isMonthDrawerExpanded)
        #expect(!state.showsMonthGrid)
        #expect(PlanSchedulePresentation.monthDrawerTitle(isExpanded: false) == "Show month")

        state.setMonthDrawerExpanded(true)
        state.collapseMonthDrawer()
        #expect(!state.isMonthDrawerExpanded)
    }
}

//
//  PlanProgramsRoutinesPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct PlanProgramsRoutinesPresentationTests {
    @Test func emptyLibrary_showsEmptyCopyAndProgramBuilder() {
        let presentation = PlanProgramsRoutinesPresentation.make(
            dynamicProgramName: nil,
            dynamicBlockSummary: nil,
            cycleWorkoutNames: [],
            splitPresets: [],
            templates: [],
            weeklySets: .empty
        )
        #expect(presentation.isEmpty)
        #expect(presentation.emptyTitle == "No program yet")
        #expect(presentation.programRows.contains { $0.kind == .buildProgram })
        if ProgramBuilderUnifiedEntryFlag.isEnabled() {
            #expect(presentation.programRows.contains {
                $0.kind == .weeklyLineup && $0.workoutId == nil && $0.title == "Weekly lineup"
            })
        }
        #expect(presentation.weeklySets.isEmpty)
    }

    @Test func activeProgramAndTemplates_buildHairlineRows() {
        let workoutId = UUID()
        let presentation = PlanProgramsRoutinesPresentation.make(
            dynamicProgramName: "Upper / Lower",
            dynamicBlockSummary: "Block 1 of 2 · Week 1",
            cycleWorkoutNames: [(workoutId, "Upper A")],
            splitPresets: [(UUID(), "Push Pull Legs", 6)],
            templates: [(workoutId, "Upper A", 5)],
            weeklySets: .empty
        )
        #expect(!presentation.isEmpty)
        #expect(presentation.programRows.first?.kind == .activeProgram)
        #expect(presentation.programRows.contains { $0.workoutId == workoutId })
        #expect(presentation.splitRows.count == 1)
        #expect(presentation.templateRows.first?.title == "Upper A")
    }

    @Test func activeProgram_keepsWeeklyLineupReachableWhenUnified() {
        let workoutId = UUID()
        let presentation = PlanProgramsRoutinesPresentation.make(
            dynamicProgramName: "Upper / Lower",
            dynamicBlockSummary: "Block 1 of 2 · Week 1",
            cycleWorkoutNames: [(workoutId, "Upper A")],
            splitPresets: [],
            templates: [],
            weeklySets: .empty
        )
        #expect(presentation.programRows.first?.kind == .activeProgram)
        if ProgramBuilderUnifiedEntryFlag.isEnabled() {
            #expect(presentation.programRows.contains {
                $0.id == "weekly-lineup"
                    && $0.kind == .weeklyLineup
                    && $0.workoutId == nil
                    && $0.title == "Weekly lineup"
            })
        } else {
            #expect(!presentation.programRows.contains {
                $0.id == "weekly-lineup" && $0.workoutId == nil
            })
        }
    }
}

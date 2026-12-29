//
//  ProgramBuilderUnifiedEntryTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct ProgramBuilderUnifiedEntryTests {
    @Test func flag_defaultsOnWhenUnset() {
        let suite = UserDefaults(suiteName: "fitlog.tests.program-builder-unified.\(UUID().uuidString)")!
        #expect(ProgramBuilderUnifiedEntryFlag.isEnabled(defaults: suite) == true)
        suite.set(false, forKey: ProgramBuilderUnifiedEntryFlag.userDefaultsKey)
        #expect(ProgramBuilderUnifiedEntryFlag.isEnabled(defaults: suite) == false)
        suite.set(true, forKey: ProgramBuilderUnifiedEntryFlag.userDefaultsKey)
        #expect(ProgramBuilderUnifiedEntryFlag.isEnabled(defaults: suite) == true)
    }

    @Test func fiveEntryPoints_reachBuilderEntryWhenUnified() {
        for entry in ProgramBuilderEntryPoint.allCases {
            #expect(
                ProgramBuilderEntryRouting.destination(for: entry, unifiedEntryEnabled: true) == .builderEntry,
                "\(entry.rawValue) should open the builder entry"
            )
        }
    }

    @Test func fiveEntryPoints_keepLegacyDestinationsWhenFlagOff() {
        #expect(ProgramBuilderEntryRouting.destination(for: .homeAddMenu, unifiedEntryEnabled: false) == .planProgramSurface)
        #expect(ProgramBuilderEntryRouting.destination(for: .firstRunHero, unifiedEntryEnabled: false) == .planProgramSurface)
        #expect(ProgramBuilderEntryRouting.destination(for: .assignWorkoutsBanner, unifiedEntryEnabled: false) == .planProgramSurface)
        #expect(ProgramBuilderEntryRouting.destination(for: .planToolbar, unifiedEntryEnabled: false) == .weeklyLineupSheet)
        #expect(ProgramBuilderEntryRouting.destination(for: .coach, unifiedEntryEnabled: false) == .builderEntry)
    }

    @Test func recommendedBadge_sitsOnQuickStartForColdStart() {
        #expect(ProgramBuilderRecommendation.recommendedRoute(shouldPromoteQuickStart: true) == .quickStart)
        #expect(ProgramBuilderRecommendation.recommendedRoute(shouldPromoteQuickStart: false) == .guidedCoach)
    }

    @Test func unifiedCopy_usesOneName() {
        #expect(ProgramBuilderCopy.title(legacy: "Program builder", unifiedEntryEnabled: true) == "Build a program")
        #expect(ProgramBuilderCopy.title(legacy: "Program", unifiedEntryEnabled: true) == "Build a program")
        #expect(ProgramBuilderCopy.title(legacy: "Custom build", unifiedEntryEnabled: true) == "Build a program")
        #expect(ProgramBuilderCopy.title(legacy: "Quick Start", unifiedEntryEnabled: true) == "Build a program")
        #expect(ProgramBuilderCopy.title(legacy: "Apply Split", unifiedEntryEnabled: true) == "Build a program")
        #expect(ProgramBuilderCopy.title(legacy: "Program builder", unifiedEntryEnabled: false) == "Program builder")
        #expect(ProgramBuilderCopy.rampInToggleTitle(unifiedEntryEnabled: true) == "Ramp-in")
        #expect(ProgramBuilderCopy.rampInToggleTitle(unifiedEntryEnabled: false) == "Week-1 Ramp-in")
        #expect(RampInBuilderTogglePlacement.showsOnDownstreamBuilderScreen(unifiedEntryEnabled: true) == false)
        #expect(RampInBuilderTogglePlacement.showsOnDownstreamBuilderScreen(unifiedEntryEnabled: false) == true)
        #expect(
            RampInBuilderTogglePlacement.showsOnDownstreamBuilderScreen(
                unifiedEntryEnabled: true,
                isDirectEditorRoot: true
            )
        )
        #expect(
            RampInBuilderTogglePlacement.showsOnDownstreamBuilderScreen(
                unifiedEntryEnabled: true,
                isDirectEditorRoot: false
            ) == false
        )
    }

    @Test func splitRow_exposesTappedPresetID() {
        let presetID = UUID()
        let presentation = PlanProgramsRoutinesPresentation.make(
            dynamicProgramName: nil,
            dynamicBlockSummary: nil,
            cycleWorkoutNames: [],
            splitPresets: [(presetID, "Push Pull Legs", 6)],
            templates: [],
            weeklySets: .empty
        )
        let row = presentation.splitRows.first
        #expect(row?.splitPresetId == presetID)
        #expect(PlanSplitRowLoad.presetID(for: row!) == presetID)
        #expect(ProgramBuilderSplitHydration.opensEditor(hydrateFromState: false, hydrateSplitPresetId: presetID))
        #expect(ProgramBuilderSplitHydration.opensEditor(hydrateFromState: false, hydrateSplitPresetId: nil) == false)
    }
}

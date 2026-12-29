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
        #expect(FirstRunGuidanceCopy.checklistPlan == "Try Plan / Build a program")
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

    @Test func builderSheet_marksPlanChecklistAndSuppressesTips() throws {
        let testsDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let root = testsDir.deletingLastPathComponent()
        let url = root.appending(path: "FitLog/SplitBuilderView.swift")
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let source = try String(contentsOf: url, encoding: .utf8)
        #expect(source.contains("userPreferences.gettingStartedTriedPlan = true"))
        #expect(source.contains("firstRunGuidance?.blockingSheetPresented = true"))
    }

    @Test func nestedBuilderDismiss_clearsTipSuppressionWhenActiveProgramCloses() throws {
        let testsDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let root = testsDir.deletingLastPathComponent()
        func source(_ relativePath: String) throws -> String? {
            let url = root.appending(path: relativePath)
            guard FileManager.default.fileExists(atPath: url.path) else { return nil }
            return try String(contentsOf: url, encoding: .utf8)
        }
        guard let detail = try source("FitLog/Features/DynamicProgram/Views/ActiveProgramDetailView.swift"),
              let home = try source("FitLog/HomeView.swift"),
              let plan = try source("FitLog/PlanCalendarView.swift")
        else { return }
        #expect(detail.contains("firstRunGuidance?.blockingSheetPresented = true"))
        #expect(home.contains("showActiveProgramDetail, onDismiss:"))
        #expect(plan.contains("showActiveProgramDetail, onDismiss:"))
        #expect(plan.contains("Use \\(ProgramBuilderCopy.coachMenuTitle) in Coach"))
    }

    @Test func activeDynamicProgram_exposesWeeklyLineupWhenUnified() {
        let presentation = PlanProgramsRoutinesPresentation.make(
            dynamicProgramName: "Push Pull Legs",
            dynamicBlockSummary: "Block 1 of 3 · Week 1",
            cycleWorkoutNames: [],
            splitPresets: [],
            templates: [],
            weeklySets: .empty
        )
        let lineup = presentation.programRows.first { $0.id == "weekly-lineup" && $0.workoutId == nil }
        if ProgramBuilderUnifiedEntryFlag.isEnabled() {
            #expect(lineup?.title == "Weekly lineup")
            #expect(lineup?.kind == .weeklyLineup)
            #expect(lineup?.subtitle == "Your generated program controls this lineup")
        } else {
            #expect(lineup == nil)
        }
    }
}

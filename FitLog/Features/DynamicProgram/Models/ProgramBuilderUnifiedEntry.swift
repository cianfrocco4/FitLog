//
//  ProgramBuilderUnifiedEntry.swift
//  FitLog
//
//  Flag, routing, copy, and recommendation helpers for Build a program.
//

import Foundation

/// Rollback flag for unified Build a program entry and naming.
/// DEBUG and tests default on. Release stays off until later builder PRs land.
enum ProgramBuilderUnifiedEntryFlag {
    static let userDefaultsKey = "fitlog.programBuilder.unifiedEntry"

    static func isEnabled(defaults: UserDefaults = .standard) -> Bool {
        if defaults.object(forKey: userDefaultsKey) != nil {
            return defaults.bool(forKey: userDefaultsKey)
        }
        #if DEBUG
        return true
        #else
        return false
        #endif
    }
}

enum ProgramBuilderEntryPoint: String, CaseIterable, Sendable {
    case homeAddMenu
    case firstRunHero
    case assignWorkoutsBanner
    case planToolbar
    case coach
}

enum ProgramBuilderEntryDestination: Equatable, Sendable {
    /// Opens `ProgramBuilderEntryView` with no Plan hop and no delay.
    case builderEntry
    /// Legacy Home hop: switch to Plan, wait, then present the schedule sheet.
    case planProgramSurface
    /// Legacy Plan toolbar: present the schedule sheet.
    case weeklyLineupSheet
}

enum ProgramBuilderEntryRouting {
    static func destination(
        for entry: ProgramBuilderEntryPoint,
        unifiedEntryEnabled: Bool = ProgramBuilderUnifiedEntryFlag.isEnabled()
    ) -> ProgramBuilderEntryDestination {
        if unifiedEntryEnabled {
            return .builderEntry
        }
        switch entry {
        case .homeAddMenu, .firstRunHero, .assignWorkoutsBanner:
            return .planProgramSurface
        case .planToolbar:
            return .weeklyLineupSheet
        case .coach:
            return .builderEntry
        }
    }
}

enum ProgramBuilderCopy {
    static let unifiedTitle = "Build a program"
    static let weeklyLineupTitle = "Weekly lineup"

    static func title(
        legacy: String,
        unifiedEntryEnabled: Bool = ProgramBuilderUnifiedEntryFlag.isEnabled()
    ) -> String {
        unifiedEntryEnabled ? unifiedTitle : legacy
    }

    static var entryTitle: String { title(legacy: "Program builder") }
    static var homeAddMenuTitle: String { title(legacy: "Build program") }
    static var homeBannerActionTitle: String { title(legacy: "Open Program builder") }
    static var firstRunHeroTitle: String { title(legacy: "Build a weekly program") }
    static var planToolbarTitle: String { title(legacy: "Program") }
    static var planProgramsRowTitle: String { title(legacy: "Program builder") }
    static var coachMenuTitle: String { title(legacy: "Program builder") }
    static var templatesTitle: String { title(legacy: "Quick Start") }
    static var customBuildTitle: String { title(legacy: "Custom build") }
    static var applySplitTitle: String { title(legacy: "Apply Split") }
    static var emptyHeroActionTitle: String { title(legacy: "Build a weekly program") }
    static var weeklyLineupSheetTitle: String {
        ProgramBuilderUnifiedEntryFlag.isEnabled() ? weeklyLineupTitle : "Program"
    }

    static func rampInToggleTitle(
        unifiedEntryEnabled: Bool = ProgramBuilderUnifiedEntryFlag.isEnabled()
    ) -> String {
        unifiedEntryEnabled ? "Ramp-in" : "Week-1 Ramp-in"
    }
}

enum ProgramBuilderRecommendation {
    /// Cold-start users get Templates. Everyone else gets Guided Coach.
    static func recommendedRoute(shouldPromoteQuickStart: Bool) -> ProgramBuilderRoute {
        shouldPromoteQuickStart ? .quickStart : .guidedCoach
    }
}

enum RampInBuilderTogglePlacement {
    static func showsOnDownstreamBuilderScreen(
        unifiedEntryEnabled: Bool = ProgramBuilderUnifiedEntryFlag.isEnabled()
    ) -> Bool {
        !unifiedEntryEnabled
    }

    /// Direct editor journeys skip the entry screen, so they still need the toggle.
    static func showsOnDirectEditor(
        skippedEntryScreen: Bool,
        unifiedEntryEnabled: Bool = ProgramBuilderUnifiedEntryFlag.isEnabled()
    ) -> Bool {
        skippedEntryScreen || showsOnDownstreamBuilderScreen(unifiedEntryEnabled: unifiedEntryEnabled)
    }
}

enum PlanSplitRowLoad {
    static func presetID(for row: PlanProgramsRowPresentation) -> UUID? {
        guard row.kind == .split else { return nil }
        return row.splitPresetId
    }
}

enum ProgramBuilderSplitHydration {
    static func opensEditor(
        hydrateFromState: Bool,
        hydrateSplitPresetId: UUID?
    ) -> Bool {
        hydrateFromState || hydrateSplitPresetId != nil
    }
}

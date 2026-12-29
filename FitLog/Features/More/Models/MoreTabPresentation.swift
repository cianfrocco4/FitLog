//
//  MoreTabPresentation.swift
//  FitLog
//
//  Grouped More-tab sections and sentence-case row titles.
//  Personal records and body progress live on History Overview.
//

import Foundation

enum MoreTabSection: String, CaseIterable, Identifiable, Sendable {
    case training
    case accountAndPremium
    case data
    case legal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .training: return "Training"
        case .accountAndPremium: return "Account & Premium"
        case .data: return "Data"
        case .legal: return "Legal"
        }
    }
}

enum MoreTabPresentation {
    static let injuriesAndLimitations = "Injuries & limitations"
    static let trainingPresets = "Training presets"
    static let consistencyLock = "Consistency Lock"
    static let exerciseLibrary = "Exercise library"
    static let loadIncrements = "Load increments"
    static let restTimerAlerts = "Rest timer alerts"
    static let replayTips = FirstRunGuidanceCopy.replayTips
    static let account = "Account"
    static let subscription = "Subscription"
    static let dataAndIntegrations = "Data & integrations"
    static let exportWorkoutsCSV = "Export workouts (CSV)"

    static let accountHintSignedIn = "Opens account details, sign out, and delete account"
    static let accountHintLocalOnly = "Opens sign-in and erase-all-data options"

    static func sectionTitles() -> [String] {
        MoreTabSection.allCases.map(\.title)
    }

    static func rowTitles(in section: MoreTabSection) -> [String] {
        switch section {
        case .training:
            return [injuriesAndLimitations, trainingPresets, consistencyLock, exerciseLibrary, loadIncrements, restTimerAlerts, replayTips]
        case .accountAndPremium:
            return [account, subscription]
        case .data:
            return [dataAndIntegrations, exportWorkoutsCSV]
        case .legal:
            return ["Terms of Use", "Privacy Policy", "Support"]
        }
    }
}

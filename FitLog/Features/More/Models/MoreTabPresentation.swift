//
//  MoreTabPresentation.swift
//  FitLog
//
//  Grouped More-tab sections and sentence-case row titles.
//

import Foundation

enum MoreTabSection: String, CaseIterable, Identifiable, Sendable {
    case progress
    case training
    case accountAndPremium
    case data
    case legal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .progress: return "Progress"
        case .training: return "Training"
        case .accountAndPremium: return "Account & Premium"
        case .data: return "Data"
        case .legal: return "Legal"
        }
    }
}

enum MoreTabPresentation {
    static let personalRecords = "Personal records"
    static let bodyMeasurements = "Body measurements"
    static let progressPhotos = "Progress photos"
    static let injuriesAndLimitations = "Injuries & limitations"
    static let consistencyLock = "Consistency Lock"
    static let exerciseLibrary = "Exercise library"
    static let loadIncrements = "Load increments"
    static let restTimerAlerts = "Rest timer alerts"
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
        case .progress:
            return [personalRecords, bodyMeasurements, progressPhotos]
        case .training:
            return [injuriesAndLimitations, consistencyLock, exerciseLibrary, loadIncrements, restTimerAlerts]
        case .accountAndPremium:
            return [account, subscription]
        case .data:
            return [dataAndIntegrations, exportWorkoutsCSV]
        case .legal:
            return ["Terms of Use", "Privacy Policy", "Support"]
        }
    }
}

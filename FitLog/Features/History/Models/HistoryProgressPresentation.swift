//
//  HistoryProgressPresentation.swift
//  FitLog
//
//  History owns personal records and body progress. These destinations stay
//  free, matching the previous More-tab screens, and sit below the Overview
//  hero chart so the 30-day trend stays the first progress surface.
//

import Foundation

enum HistoryProgressDestination: String, CaseIterable, Identifiable, Sendable {
    case personalRecords
    case bodyMeasurements
    case progressPhotos

    var id: String { rawValue }

    var title: String {
        switch self {
        case .personalRecords: return "Personal records"
        case .bodyMeasurements: return "Body measurements"
        case .progressPhotos: return "Progress photos"
        }
    }

    var systemImage: String {
        switch self {
        case .personalRecords: return "trophy.fill"
        case .bodyMeasurements: return "figure.stand"
        case .progressPhotos: return "photo.on.rectangle.angled"
        }
    }

    var accessibilityHint: String {
        switch self {
        case .personalRecords:
            return "Opens your all-time personal records"
        case .bodyMeasurements:
            return "Opens body weight and measurement history"
        case .progressPhotos:
            return "Opens on-device progress photos"
        }
    }

    var accessibilityIdentifier: String {
        switch self {
        case .personalRecords: return FitLogA11yID.historyProgressPersonalRecords
        case .bodyMeasurements: return FitLogA11yID.historyProgressBodyMeasurements
        case .progressPhotos: return FitLogA11yID.historyProgressProgressPhotos
        }
    }

    /// These screens shipped as free More-tab destinations. History keeps that gate.
    var requiresPremium: Bool { false }
}

enum HistoryProgressPresentation {
    static let sectionTitle = "Records & body"
    static let sectionFooter = "Personal records, measurements, and photos live with History."

    static var overviewDestinations: [HistoryProgressDestination] {
        HistoryProgressDestination.allCases
    }

    static var overviewRowTitles: [String] {
        overviewDestinations.map(\.title)
    }

    /// More no longer lists these as primary rows. History is the single home.
    static let moreTabDuplicatesProgressDestinations = false

    static func isReachableWithoutPremium(_ destination: HistoryProgressDestination) -> Bool {
        !destination.requiresPremium
    }

    static func moreTabShouldList(_ destination: HistoryProgressDestination) -> Bool {
        moreTabDuplicatesProgressDestinations && overviewDestinations.contains(destination)
    }
}

//
//  OfflineFirstConfidencePresentation.swift
//  FitLog
//
//  Quiet offline-first trust copy. Free of SwiftUI so unit tests can lock
//  accuracy against the published privacy label.
//

import Foundation

enum OfflineFirstConfidenceSurface: String, Equatable, Sendable, CaseIterable {
    case home
    case dataAndIntegrations
    case onboardingWelcome
}

enum OfflineFirstConfidencePresentation {
    /// First-run welcome footer. Specific about logging, History, and Plan.
    static let onboardingFooter =
        "Logging, History, and Plan work offline and stay on this iPhone. No account required to log workouts."

    /// Data & Integrations note, shown beside local snapshots and backups.
    static let dataAndIntegrationsNote =
        "Workout logging, History, and Plan work offline and stay stored on this iPhone. No account is required to log workouts. Premium status checks can use the network on launch. Optional AI Coach and form guides use the network when those features run. Apple Health sync stays on this iPhone when you enable it."

    static let forbiddenOverclaimPhrases: [String] = [
        "collect nothing",
        "we collect nothing",
        "no data collected",
        "data not collected",
        "zero data",
        "nothing ever leaves",
        "never leaves your device",
        "zero data ever leaves"
    ]

    static var allUserFacingCopy: [String] {
        [onboardingFooter, dataAndIntegrationsNote]
    }

    /// Home stays uncluttered after the pass 2 simplification. Trust copy lives
    /// on first-run welcome and Data & Integrations only.
    static func isVisible(on surface: OfflineFirstConfidenceSurface) -> Bool {
        switch surface {
        case .home:
            return false
        case .dataAndIntegrations, .onboardingWelcome:
            return true
        }
    }

    static func copy(for surface: OfflineFirstConfidenceSurface) -> String? {
        guard isVisible(on: surface) else { return nil }
        switch surface {
        case .home:
            return nil
        case .dataAndIntegrations:
            return dataAndIntegrationsNote
        case .onboardingWelcome:
            return onboardingFooter
        }
    }

    static func containsPrivacyOverclaim(_ copy: String) -> Bool {
        forbiddenOverclaimPhrases.contains { phrase in
            copy.localizedCaseInsensitiveContains(phrase)
        }
    }
}

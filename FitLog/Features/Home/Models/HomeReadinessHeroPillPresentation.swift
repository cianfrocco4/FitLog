//
//  HomeReadinessHeroPillPresentation.swift
//  FitLog
//
//  Compact Home hero readiness disclosure: status, optional score, and tier.
//

import Foundation

enum HomeReadinessHeroDotTier: String, Equatable, Sendable {
    case ready
    case moderate
    case recover
    case neutral

    static func make(for band: ReadinessBand) -> HomeReadinessHeroDotTier {
        switch band {
        case .optimal, .good:
            return .ready
        case .moderate:
            return .moderate
        case .low:
            return .recover
        }
    }
}

struct HomeReadinessHeroPillPresentation: Equatable, Sendable {
    let label: String
    let score: Int?
    let dotTier: HomeReadinessHeroDotTier

    /// Visible pill copy without the status dot or chevron.
    var title: String {
        if let score {
            return "\(label) · \(score)"
        }
        return label
    }

    var accessibilityLabel: String {
        if let score {
            return "Readiness score \(score) out of 100. \(label)."
        }
        return label
    }

    static func make(
        score: ReadinessScore?,
        isLoading: Bool,
        healthConnectState: ReadinessHealthConnectState
    ) -> HomeReadinessHeroPillPresentation {
        let strip = HomeReadinessStripPresentation.make(
            score: score,
            isLoading: isLoading,
            healthConnectState: healthConnectState
        )
        switch strip.kind {
        case .connectHealth:
            return HomeReadinessHeroPillPresentation(
                label: "Readiness needs Apple Health",
                score: nil,
                dotTier: .neutral
            )
        case .noRecoveryData:
            return HomeReadinessHeroPillPresentation(
                label: "No recovery data yet",
                score: nil,
                dotTier: .neutral
            )
        case .loading:
            return HomeReadinessHeroPillPresentation(
                label: "Updating readiness",
                score: nil,
                dotTier: .neutral
            )
        case .measured(let value, let status):
            let band = score?.band ?? .moderate
            return HomeReadinessHeroPillPresentation(
                label: status,
                score: value,
                dotTier: .make(for: band)
            )
        case .unavailable:
            return HomeReadinessHeroPillPresentation(
                label: "Readiness",
                score: nil,
                dotTier: .neutral
            )
        }
    }
}

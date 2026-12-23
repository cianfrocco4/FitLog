//
//  HomeReadinessStripPresentation.swift
//  FitLog
//
//  Compact Home readiness row: measured score vs Connect Apple Health.
//

import Foundation

enum HomeReadinessStripKind: Equatable, Sendable {
    case connectHealth
    case noRecoveryData
    case loading
    case measured(score: Int, status: String)
    case unavailable
}

struct HomeReadinessStripPresentation: Equatable, Sendable {
    let kind: HomeReadinessStripKind

    var title: String {
        switch kind {
        case .connectHealth:
            return "Connect Apple Health"
        case .noRecoveryData:
            return "No recovery data yet"
        case .loading:
            return "Readiness"
        case .measured(let score, let status):
            return "Readiness \(score) · \(status)"
        case .unavailable:
            return "Readiness"
        }
    }

    var subtitle: String? {
        switch kind {
        case .connectHealth, .noRecoveryData:
            return nil
        case .loading:
            return "Updating…"
        case .measured:
            return nil
        case .unavailable:
            return "Score unavailable"
        }
    }

    var accessibilityLabel: String {
        switch kind {
        case .connectHealth:
            return "Connect Apple Health"
        case .noRecoveryData:
            return "No recovery data yet"
        case .loading:
            return "Updating readiness"
        case .measured(let score, let status):
            return "Readiness score \(score) out of 100. \(status)."
        case .unavailable:
            return "Readiness score unavailable"
        }
    }

    var accessibilityHint: String {
        switch kind {
        case .connectHealth:
            return "Requests permission to read sleep, heart rate, and HRV from Apple Health"
        case .noRecoveryData:
            return "Checks Apple Health samples and explains how to turn on Carbide sharing"
        case .loading, .measured, .unavailable:
            return "Opens readiness details and how your score is calculated"
        }
    }

    var connectsHealthOnTap: Bool {
        kind == .connectHealth || kind == .noRecoveryData
    }

    /// Home shows a measured score only when recovery metrics (or the UI-test fixture) are present.
    /// Training-load-only scores stay behind the Connect Apple Health row.
    static func make(
        score: ReadinessScore?,
        isLoading: Bool,
        healthConnectState: ReadinessHealthConnectState
    ) -> HomeReadinessStripPresentation {
        if showsConnectPrompt(score: score, healthConnectState: healthConnectState) {
            return HomeReadinessStripPresentation(kind: .connectHealth)
        }
        if showsNoRecoveryDataPrompt(score: score, healthConnectState: healthConnectState) {
            return HomeReadinessStripPresentation(kind: .noRecoveryData)
        }
        if isLoading, score == nil || score?.isMeasured != true {
            return HomeReadinessStripPresentation(kind: .loading)
        }
        if let score, score.isMeasured, showsMeasuredScore(score: score, healthConnectState: healthConnectState) {
            return HomeReadinessStripPresentation(
                kind: .measured(score: score.score, status: compactStatus(for: score.band))
            )
        }
        if isLoading {
            return HomeReadinessStripPresentation(kind: .loading)
        }
        return HomeReadinessStripPresentation(kind: .unavailable)
    }

    static func compactStatus(for band: ReadinessBand) -> String {
        switch band {
        case .optimal: return "Ready to push"
        case .good: return "Ready"
        case .moderate: return "Moderate"
        case .low: return "Recover"
        }
    }

    static func showsConnectPrompt(
        score: ReadinessScore?,
        healthConnectState: ReadinessHealthConnectState
    ) -> Bool {
        switch healthConnectState {
        case .connect:
            return score?.hasHealthRecoveryMetrics != true
        case .noData, .hidden:
            return false
        }
    }

    static func showsNoRecoveryDataPrompt(
        score: ReadinessScore?,
        healthConnectState: ReadinessHealthConnectState
    ) -> Bool {
        healthConnectState == .noData && score?.hasHealthRecoveryMetrics != true
    }

    static func showsMeasuredScore(
        score: ReadinessScore,
        healthConnectState: ReadinessHealthConnectState
    ) -> Bool {
        if score.hasHealthRecoveryMetrics { return true }
        // HealthKit unavailable: still show a training-load score rather than a dead Connect prompt.
        return healthConnectState == .hidden
    }
}

extension ReadinessScore {
    /// True when HRV, sleep, or resting heart rate contributed to the score.
    var hasHealthRecoveryMetrics: Bool {
        components.contains { $0.isAvailable && $0.kind != .trainingLoad }
    }
}

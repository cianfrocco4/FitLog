//
//  HomeAppleHealthConnectPolicy.swift
//  FitLog
//
//  Home Connect Apple Health tap: request the system sheet when undetermined,
//  otherwise explain how to enable access. Read authorization is opaque, so a
//  finished request with no recovery metrics is treated as needing guidance.
//

import Foundation

enum HomeAppleHealthRequestStatus: Equatable, Sendable {
    case unavailable
    case shouldRequest
    case alreadyRequested
}

enum HomeAppleHealthConnectAction: Equatable, Sendable {
    case requestAuthorization
    case refreshThenGuideIfNeeded
    case presentPermissionGuidance
    case presentUnavailableGuidance
}

enum HomeAppleHealthConnectOutcome: Equatable, Sendable {
    case connected
    case presentPermissionGuidance
    case presentUnavailableGuidance
}

enum HomeAppleHealthGuidanceKind: String, Equatable, Sendable, Identifiable {
    case permissions
    case unavailable

    var id: String { rawValue }
}

enum HomeAppleHealthConnectPolicy {
    static let guidanceTitle = "Turn on Apple Health for Carbide"
    static let guidanceMessage = "Carbide reads sleep, HRV, and resting heart rate from Apple Health. If those categories are off, iOS will not show the permission sheet again. Open the Health app → Sharing → Apps → Carbide and turn them on, or use Settings → Privacy & Security → Health → Carbide."
    static let unavailableTitle = "Apple Health isn’t available"
    static let unavailableMessage = "This device can’t read Apple Health data, so Carbide uses training load for readiness. Sleep, HRV, and resting heart rate need an iPhone with Apple Health."
    static let openSettingsTitle = "Open Settings"
    static let openHealthTitle = "Open Health"
    static let dismissTitle = "Dismiss"

    /// First tap requests HealthKit when the prompt is still undetermined.
    /// Unavailable Health explains that this device cannot read Health data.
    /// Restricted or already-prompted states skip the silent no-op and explain
    /// how to turn Carbide sharing on.
    static func actionOnTap(
        isHealthDataAvailable: Bool,
        requestStatus: HomeAppleHealthRequestStatus
    ) -> HomeAppleHealthConnectAction {
        guard isHealthDataAvailable else { return .presentUnavailableGuidance }
        switch requestStatus {
        case .unavailable:
            return .presentPermissionGuidance
        case .shouldRequest:
            return .requestAuthorization
        case .alreadyRequested:
            return .refreshThenGuideIfNeeded
        }
    }

    /// After a connect attempt, HealthKit still will not say whether read access
    /// was granted. Recovery metrics (including baselines) mean the read worked.
    /// A first system sheet with no samples is treated as connected-with-no-data,
    /// matching readiness. Guidance is reserved for a later tap, when iOS will
    /// not present the sheet again.
    static func outcomeAfterConnectAttempt(
        didPresentSystemSheet: Bool,
        hasHealthMetrics: Bool
    ) -> HomeAppleHealthConnectOutcome {
        if hasHealthMetrics { return .connected }
        if didPresentSystemSheet { return .connected }
        return .presentPermissionGuidance
    }
}

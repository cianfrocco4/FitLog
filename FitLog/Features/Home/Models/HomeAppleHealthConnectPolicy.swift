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
}

enum HomeAppleHealthConnectOutcome: Equatable, Sendable {
    case connected
    case presentPermissionGuidance
}

enum HomeAppleHealthConnectPolicy {
    static let guidanceTitle = "Turn on Apple Health for Carbide"
    static let guidanceMessage = "Carbide reads sleep, HRV, and resting heart rate from Apple Health. If you dismissed or denied the permission sheet, iOS will not show it again. Open the Health app → Sharing → Apps → Carbide and turn those categories on, or use Settings → Privacy & Security → Health → Carbide."
    static let openSettingsTitle = "Open Settings"
    static let openHealthTitle = "Open Health"
    static let dismissTitle = "Dismiss"

    /// First tap requests HealthKit when the prompt is still undetermined.
    /// Unavailable, restricted, or already-prompted states skip the silent no-op
    /// and send the user to permission guidance.
    static func actionOnTap(
        isHealthDataAvailable: Bool,
        requestStatus: HomeAppleHealthRequestStatus
    ) -> HomeAppleHealthConnectAction {
        guard isHealthDataAvailable else { return .presentPermissionGuidance }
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

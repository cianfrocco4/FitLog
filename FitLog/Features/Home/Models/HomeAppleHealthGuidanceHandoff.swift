//
//  HomeAppleHealthGuidanceHandoff.swift
//  FitLog
//
//  Apple Health guidance cannot present on Home while Adjust or the readiness
//  why-sheet is already up. iOS silently drops that second sheet.
//

import Foundation

enum HomeAppleHealthGuidanceHost: Equatable, Sendable {
    case home
    case dailyAdjust
    case readinessWhy
}

enum HomeAppleHealthGuidanceHandoff {
    static func guidanceKind(
        from outcome: HomeAppleHealthConnectOutcome
    ) -> HomeAppleHealthGuidanceKind? {
        switch outcome {
        case .connected:
            return nil
        case .presentPermissionGuidance:
            return .permissions
        case .presentUnavailableGuidance:
            return .unavailable
        }
    }

    /// Prefer the sheet the user is already in. Home is last so a Connect tap
    /// inside Adjust or Why today is adjusted is never assigned to a covered Home.
    static func host(
        isDailyAdjustPresented: Bool,
        isReadinessWhyPresented: Bool
    ) -> HomeAppleHealthGuidanceHost {
        if isDailyAdjustPresented { return .dailyAdjust }
        if isReadinessWhyPresented { return .readinessWhy }
        return .home
    }

    static func presentsOnHome(
        isDailyAdjustPresented: Bool,
        isReadinessWhyPresented: Bool
    ) -> Bool {
        host(
            isDailyAdjustPresented: isDailyAdjustPresented,
            isReadinessWhyPresented: isReadinessWhyPresented
        ) == .home
    }

    /// Route a finished connect onto the sheet that is presented now, even if
    /// the tap started on Home before Adjust or Why today is adjusted opened.
    static func routedGuidance(
        outcome: HomeAppleHealthConnectOutcome,
        isDailyAdjustPresented: Bool,
        isReadinessWhyPresented: Bool
    ) -> (host: HomeAppleHealthGuidanceHost, kind: HomeAppleHealthGuidanceKind?) {
        (
            host(
                isDailyAdjustPresented: isDailyAdjustPresented,
                isReadinessWhyPresented: isReadinessWhyPresented
            ),
            guidanceKind(from: outcome)
        )
    }
}

struct HomeAppleHealthGuidanceHandoffState: Equatable, Sendable {
    var isDailyAdjustPresented = false
    var isReadinessWhyPresented = false
    var homeGuidance: HomeAppleHealthGuidanceKind?
    var dailyAdjustGuidance: HomeAppleHealthGuidanceKind?
    var readinessWhyGuidance: HomeAppleHealthGuidanceKind?

    var presentedHost: HomeAppleHealthGuidanceHost {
        HomeAppleHealthGuidanceHandoff.host(
            isDailyAdjustPresented: isDailyAdjustPresented,
            isReadinessWhyPresented: isReadinessWhyPresented
        )
    }

    mutating func presentDailyAdjust() {
        isDailyAdjustPresented = true
    }

    mutating func dismissDailyAdjust() {
        isDailyAdjustPresented = false
        dailyAdjustGuidance = nil
    }

    mutating func presentReadinessWhy() {
        isReadinessWhyPresented = true
    }

    mutating func dismissReadinessWhy() {
        isReadinessWhyPresented = false
        readinessWhyGuidance = nil
    }

    mutating func requestGuidance(_ kind: HomeAppleHealthGuidanceKind) {
        switch presentedHost {
        case .home:
            homeGuidance = kind
        case .dailyAdjust:
            dailyAdjustGuidance = kind
            homeGuidance = nil
        case .readinessWhy:
            readinessWhyGuidance = kind
            homeGuidance = nil
        }
    }

    mutating func dismissGuidance() {
        homeGuidance = nil
        dailyAdjustGuidance = nil
        readinessWhyGuidance = nil
    }

    /// True when guidance is showing on the sheet that is actually presented.
    var guidanceIsVisibleOnPresentedHost: Bool {
        switch presentedHost {
        case .home:
            return homeGuidance != nil
        case .dailyAdjust:
            return dailyAdjustGuidance != nil && homeGuidance == nil
        case .readinessWhy:
            return readinessWhyGuidance != nil && homeGuidance == nil
        }
    }
}

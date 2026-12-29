//
//  FirstRunGuidanceCoordinator.swift
//  FitLog
//
//  Pure first-run tip eligibility, sequence order, and no-stacking rules.
//

import Foundation

struct FirstRunGuidanceSnapshot: Equatable, Sendable {
    var onboardingPresented: Bool
    var hasCompletedOnboarding: Bool
    var completedSessionCount: Int
    var workoutStarted: Bool
    var workoutInProgress: Bool
    var firstSetLogged: Bool
    var restBarPresented: Bool
    var restStepCompleted: Bool
    var paywallPresented: Bool
    var reviewPromptPresented: Bool
    var toastVisible: Bool
    var firstRunSheetBlocking: Bool
    var currentTab: FirstRunTab
    var todayStartVisible: Bool
    var dismissedTipIDs: Set<String>

    static let idle = FirstRunGuidanceSnapshot(
        onboardingPresented: false,
        hasCompletedOnboarding: true,
        completedSessionCount: 0,
        workoutStarted: false,
        workoutInProgress: false,
        firstSetLogged: false,
        restBarPresented: false,
        restStepCompleted: false,
        paywallPresented: false,
        reviewPromptPresented: false,
        toastVisible: false,
        firstRunSheetBlocking: false,
        currentTab: .home,
        todayStartVisible: true,
        dismissedTipIDs: []
    )
}

enum FirstRunGuidanceCoordinator {
    /// Tips wait until onboarding closes, and never stack with the paywall,
    /// the review prompt, a visible toast, or a post-onboarding first-run sheet.
    static func allowsTipPresentation(_ snapshot: FirstRunGuidanceSnapshot) -> Bool {
        snapshot.hasCompletedOnboarding
            && !snapshot.onboardingPresented
            && !snapshot.paywallPresented
            && !snapshot.reviewPromptPresented
            && !snapshot.toastVisible
            && !snapshot.firstRunSheetBlocking
    }

    static func workoutSequenceTip(_ snapshot: FirstRunGuidanceSnapshot) -> FirstRunTipID? {
        guard snapshot.completedSessionCount == 0 else { return nil }

        if !snapshot.workoutStarted && !snapshot.workoutInProgress {
            guard snapshot.todayStartVisible, snapshot.currentTab == .home else { return nil }
            return undismissed(.startFirstWorkout, in: snapshot)
        }

        if !snapshot.firstSetLogged {
            guard snapshot.workoutInProgress else { return nil }
            return undismissed(.logFirstSet, in: snapshot)
        }

        if snapshot.workoutInProgress, snapshot.restBarPresented, !snapshot.restStepCompleted {
            return undismissed(.restBar, in: snapshot)
        }

        if snapshot.workoutInProgress, snapshot.firstSetLogged {
            let restGateOpen = snapshot.restStepCompleted || !snapshot.restBarPresented
            guard restGateOpen else { return nil }
            return undismissed(.finishWorkout, in: snapshot)
        }

        return nil
    }

    static func tabTip(_ snapshot: FirstRunGuidanceSnapshot) -> FirstRunTipID? {
        undismissed(FirstRunTipID.tabTip(for: snapshot.currentTab), in: snapshot)
    }

    /// One tip at a time. Workout-sequence tips win over tab tips.
    static func activeTip(_ snapshot: FirstRunGuidanceSnapshot) -> FirstRunTipID? {
        guard allowsTipPresentation(snapshot) else { return nil }
        if let workoutTip = workoutSequenceTip(snapshot) {
            return workoutTip
        }
        return tabTip(snapshot)
    }

    static func shouldPresent(_ tip: FirstRunTipID, snapshot: FirstRunGuidanceSnapshot) -> Bool {
        activeTip(snapshot) == tip
    }

    private static func undismissed(
        _ tip: FirstRunTipID,
        in snapshot: FirstRunGuidanceSnapshot
    ) -> FirstRunTipID? {
        snapshot.dismissedTipIDs.contains(tip.rawValue) ? nil : tip
    }
}

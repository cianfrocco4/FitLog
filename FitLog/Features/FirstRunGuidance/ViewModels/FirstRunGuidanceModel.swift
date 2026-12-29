//
//  FirstRunGuidanceModel.swift
//  FitLog
//
//  Observable first-run guidance state shared by tabs and the workout sheet.
//

import Foundation
import Observation
import SwiftUI

@Observable
@MainActor
final class FirstRunGuidanceModel {
    var snapshot = FirstRunGuidanceSnapshot.idle
    var checklist = GettingStartedChecklistState.fresh
    var reviewPromptPresented = false
    var homeToastVisible = false
    var planToastVisible = false
    var workoutToastVisible = false
    var paywallPresented = false
    var todayStartVisible = false
    var firstRunSheetBlocking = false

    var toastVisible: Bool {
        homeToastVisible || planToastVisible || workoutToastVisible
    }

    var activeTip: FirstRunTipID? {
        FirstRunGuidanceCoordinator.activeTip(snapshot)
    }

    private var paywallPresentationCount = 0
    private var preferences: UserPreferences?
    private var lastRefresh: RefreshContext?

    func shouldPresent(_ tip: FirstRunTipID) -> Bool {
        FirstRunGuidanceCoordinator.shouldPresent(tip, snapshot: snapshot)
    }

    func notePaywallVisible(_ visible: Bool) {
        if visible {
            paywallPresentationCount += 1
        } else {
            paywallPresentationCount = max(0, paywallPresentationCount - 1)
        }
        paywallPresented = paywallPresentationCount > 0
    }

    func refresh(
        preferences: UserPreferences,
        completedSessionCount: Int,
        workoutInProgress: Bool,
        loggedSetCount: Int,
        restBarPresented: Bool,
        onboardingPresented: Bool,
        paywallPresented: Bool,
        toastVisible: Bool,
        currentTab: FirstRunTab,
        todayStartVisible: Bool,
        rampInActive: Bool
    ) {
        self.preferences = preferences
        lastRefresh = RefreshContext(
            preferences: preferences,
            completedSessionCount: completedSessionCount,
            workoutInProgress: workoutInProgress,
            loggedSetCount: loggedSetCount,
            restBarPresented: restBarPresented,
            onboardingPresented: onboardingPresented,
            paywallPresented: paywallPresented,
            toastVisible: toastVisible,
            currentTab: currentTab,
            todayStartVisible: todayStartVisible,
            rampInActive: rampInActive
        )

        if workoutInProgress {
            preferences.gettingStartedStartedWorkout = true
            if !snapshot.workoutStarted {
                FirstRunTipsRuntime.donateWorkoutStarted()
            }
        } else if completedSessionCount == 0, loggedSetCount == 0 {
            // Discarded first workout: restore Start coaching until a session is completed.
            preferences.gettingStartedStartedWorkout = false
        }
        if loggedSetCount > 0 {
            preferences.gettingStartedLoggedSet = true
            if !snapshot.firstSetLogged {
                FirstRunTipsRuntime.donateFirstSetLogged()
            }
        }
        if loggedSetCount > 0, snapshot.restBarPresented, !restBarPresented {
            // Rest ended. Open the Finish gate after the rest-bar step.
            preferences.gettingStartedRestStepCompleted = true
            FirstRunTipsRuntime.donateRestBarSeen()
        }
        if completedSessionCount > 0 {
            preferences.gettingStartedFinishedWorkout = true
            preferences.gettingStartedStartedWorkout = true
            preferences.gettingStartedLoggedSet = true
            if snapshot.completedSessionCount == 0 {
                FirstRunTipsRuntime.donateWorkoutFinished()
            }
        }
        if currentTab == .plan {
            preferences.gettingStartedTriedPlan = true
        }
        if rampInActive {
            preferences.gettingStartedTriedRampIn = true
        }

        checklist = GettingStartedChecklistPolicy.applyingProgress(
            to: preferences.gettingStartedChecklistState,
            workoutStarted: workoutInProgress || preferences.gettingStartedStartedWorkout,
            firstSetLogged: loggedSetCount > 0 || preferences.gettingStartedLoggedSet,
            completedSessionCount: completedSessionCount,
            openedPlan: currentTab == .plan || preferences.gettingStartedTriedPlan,
            triedRampIn: rampInActive || preferences.gettingStartedTriedRampIn
        )
        persistChecklistProgress(preferences)

        snapshot = FirstRunGuidanceSnapshot(
            onboardingPresented: onboardingPresented,
            hasCompletedOnboarding: preferences.hasCompletedOnboarding,
            completedSessionCount: completedSessionCount,
            workoutStarted: preferences.gettingStartedStartedWorkout || workoutInProgress,
            workoutInProgress: workoutInProgress,
            firstSetLogged: preferences.gettingStartedLoggedSet || loggedSetCount > 0,
            restBarPresented: restBarPresented,
            restStepCompleted: preferences.gettingStartedRestStepCompleted,
            paywallPresented: paywallPresented || self.paywallPresented,
            reviewPromptPresented: reviewPromptPresented,
            toastVisible: toastVisible || self.toastVisible,
            firstRunSheetBlocking: firstRunSheetBlocking,
            currentTab: currentTab,
            todayStartVisible: todayStartVisible || self.todayStartVisible,
            dismissedTipIDs: preferences.dismissedFirstRunTipIDs
        )
        FirstRunTipsRuntime.syncEligibility(activeTip: activeTip)
    }

    func dismissChecklist(preferences: UserPreferences) {
        preferences.gettingStartedChecklistDismissed = true
        checklist.dismissed = true
    }

    func markTipDismissed(_ tip: FirstRunTipID, preferences: UserPreferences) {
        preferences.dismissFirstRunTip(tip)
        snapshot.dismissedTipIDs.insert(tip.rawValue)
        FirstRunTipsRuntime.syncEligibility(activeTip: activeTip)
    }

    func markTipDismissed(_ tip: FirstRunTipID) {
        guard let preferences else { return }
        markTipDismissed(tip, preferences: preferences)
    }

    func replayTips(preferences: UserPreferences) {
        FirstRunTipsRuntime.resetDatastoreAndReconfigure()
        preferences.resetFirstRunGuidance()
        checklist = preferences.gettingStartedChecklistState
        snapshot.dismissedTipIDs = []
        snapshot.workoutStarted = false
        snapshot.firstSetLogged = false
        snapshot.restStepCompleted = false
        if let lastRefresh {
            refresh(
                preferences: lastRefresh.preferences,
                completedSessionCount: lastRefresh.completedSessionCount,
                workoutInProgress: lastRefresh.workoutInProgress,
                loggedSetCount: lastRefresh.loggedSetCount,
                restBarPresented: lastRefresh.restBarPresented,
                onboardingPresented: lastRefresh.onboardingPresented,
                paywallPresented: lastRefresh.paywallPresented,
                toastVisible: lastRefresh.toastVisible,
                currentTab: lastRefresh.currentTab,
                todayStartVisible: lastRefresh.todayStartVisible,
                rampInActive: lastRefresh.rampInActive
            )
        } else {
            FirstRunTipsRuntime.syncEligibility(activeTip: activeTip)
        }
    }

    private func persistChecklistProgress(_ preferences: UserPreferences) {
        preferences.gettingStartedStartedWorkout = checklist.startedWorkout
        preferences.gettingStartedLoggedSet = checklist.loggedSet
        preferences.gettingStartedFinishedWorkout = checklist.finishedWorkout
        preferences.gettingStartedTriedPlan = checklist.triedPlan
        preferences.gettingStartedTriedRampIn = checklist.triedRampIn
    }

    private struct RefreshContext {
        var preferences: UserPreferences
        var completedSessionCount: Int
        var workoutInProgress: Bool
        var loggedSetCount: Int
        var restBarPresented: Bool
        var onboardingPresented: Bool
        var paywallPresented: Bool
        var toastVisible: Bool
        var currentTab: FirstRunTab
        var todayStartVisible: Bool
        var rampInActive: Bool
    }
}

private struct FirstRunGuidanceModelKey: EnvironmentKey {
    static let defaultValue: FirstRunGuidanceModel? = nil
}

extension EnvironmentValues {
    var firstRunGuidance: FirstRunGuidanceModel? {
        get { self[FirstRunGuidanceModelKey.self] }
        set { self[FirstRunGuidanceModelKey.self] = newValue }
    }
}

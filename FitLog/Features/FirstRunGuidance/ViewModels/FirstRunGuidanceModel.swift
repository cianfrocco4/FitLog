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
    var toastVisible = false
    var paywallPresented = false
    var todayStartVisible = false

    var activeTip: FirstRunTipID? {
        FirstRunGuidanceCoordinator.activeTip(snapshot)
    }

    func shouldPresent(_ tip: FirstRunTipID) -> Bool {
        FirstRunGuidanceCoordinator.shouldPresent(tip, snapshot: snapshot)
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
        if workoutInProgress {
            preferences.gettingStartedStartedWorkout = true
            if !snapshot.workoutStarted {
                FirstRunTipsRuntime.donateWorkoutStarted()
            }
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
        } else if loggedSetCount > 0, !restBarPresented, workoutInProgress, !preferences.gettingStartedRestStepCompleted {
            // Rest can be off. Open the Finish gate so the sequence still completes.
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

    func replayTips(preferences: UserPreferences) {
        FirstRunTipsRuntime.resetDatastoreAndReconfigure()
        preferences.resetFirstRunGuidance()
        checklist = preferences.gettingStartedChecklistState
        snapshot.dismissedTipIDs = []
        snapshot.workoutStarted = false
        snapshot.firstSetLogged = false
        snapshot.restStepCompleted = false
        FirstRunTipsRuntime.syncEligibility(activeTip: activeTip)
    }

    private func persistChecklistProgress(_ preferences: UserPreferences) {
        preferences.gettingStartedStartedWorkout = checklist.startedWorkout
        preferences.gettingStartedLoggedSet = checklist.loggedSet
        preferences.gettingStartedFinishedWorkout = checklist.finishedWorkout
        preferences.gettingStartedTriedPlan = checklist.triedPlan
        preferences.gettingStartedTriedRampIn = checklist.triedRampIn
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

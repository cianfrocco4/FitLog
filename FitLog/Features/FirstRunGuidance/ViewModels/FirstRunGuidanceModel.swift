//
//  FirstRunGuidanceModel.swift
//  FitLog
//
//  Observable first-run guidance state shared by tabs and the workout sheet.
//

import Foundation
import Observation
import SwiftUI

enum FirstRunToastSource: String, Hashable, Sendable {
    case home
    case plan
    case workout
}

@Observable
@MainActor
final class FirstRunGuidanceModel {
    var snapshot = FirstRunGuidanceSnapshot.idle
    var checklist = GettingStartedChecklistState.fresh
    var reviewPromptPresented = false
    var todayStartVisible = false
    var blockingSheetPresented = false

    private var paywallPresentationCount = 0
    private var visibleToastSources: Set<FirstRunToastSource> = []
    private var preferences: UserPreferences?
    private var lastRefresh: RefreshContext?

    var paywallPresented: Bool { paywallPresentationCount > 0 }
    var toastVisible: Bool { !visibleToastSources.isEmpty }

    var activeTip: FirstRunTipID? {
        FirstRunGuidanceCoordinator.activeTip(snapshot)
    }

    func shouldPresent(_ tip: FirstRunTipID) -> Bool {
        FirstRunGuidanceCoordinator.shouldPresent(tip, snapshot: snapshot)
    }

    func beginPaywallPresentation() {
        paywallPresentationCount += 1
    }

    func endPaywallPresentation() {
        paywallPresentationCount = max(0, paywallPresentationCount - 1)
    }

    func setToastVisible(_ visible: Bool, source: FirstRunToastSource) {
        if visible {
            visibleToastSources.insert(source)
        } else {
            visibleToastSources.remove(source)
        }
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
        rampInActive: Bool,
        blockingSheetPresented: Bool? = nil
    ) {
        // The refresh argument may include a pending post-onboarding sheet so tips
        // stay hidden. Keep `self.blockingSheetPresented` as the live sheet state
        // so Home can still report when that sheet actually appears.
        let resolvedBlockingSheetPresented = blockingSheetPresented ?? self.blockingSheetPresented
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

        let workoutJustEnded = snapshot.workoutInProgress && !workoutInProgress
        if workoutInProgress {
            preferences.gettingStartedStartedWorkout = true
            if !snapshot.workoutStarted {
                FirstRunTipsRuntime.donateWorkoutStarted()
            }
        } else if workoutJustEnded, loggedSetCount == 0, completedSessionCount == 0 {
            // Discarded an empty first session. Restore the Start tip.
            preferences.gettingStartedStartedWorkout = false
            preferences.gettingStartedLoggedSet = false
            preferences.gettingStartedRestStepCompleted = false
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
        if currentTab == .history {
            preferences.gettingStartedOpenedHistory = true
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
            openedHistory: currentTab == .history || preferences.gettingStartedOpenedHistory,
            openedPlan: currentTab == .plan || preferences.gettingStartedTriedPlan,
            triedRampIn: rampInActive || preferences.gettingStartedTriedRampIn
        )
        persistChecklistProgress(preferences)

        // TipKit Start/Log Set rules follow the live session. The checklist keeps
        // the persisted "ever started" flag separately.
        let started = workoutInProgress
        let logged = loggedSetCount > 0 || preferences.gettingStartedLoggedSet
        snapshot = FirstRunGuidanceSnapshot(
            onboardingPresented: onboardingPresented,
            hasCompletedOnboarding: preferences.hasCompletedOnboarding,
            completedSessionCount: completedSessionCount,
            workoutStarted: started,
            workoutInProgress: workoutInProgress,
            firstSetLogged: logged,
            restBarPresented: restBarPresented,
            restStepCompleted: preferences.gettingStartedRestStepCompleted,
            paywallPresented: paywallPresented || self.paywallPresented,
            reviewPromptPresented: reviewPromptPresented,
            toastVisible: toastVisible || self.toastVisible,
            blockingSheetPresented: resolvedBlockingSheetPresented,
            currentTab: currentTab,
            todayStartVisible: todayStartVisible || self.todayStartVisible,
            dismissedTipIDs: preferences.dismissedFirstRunTipIDs
        )
        FirstRunTipsRuntime.syncSequenceParameters(
            workoutStarted: started,
            firstSetLogged: logged,
            restBarSeen: preferences.gettingStartedRestStepCompleted,
            workoutFinished: completedSessionCount > 0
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
        preferences.gettingStartedOpenedHistory = checklist.openedHistory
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

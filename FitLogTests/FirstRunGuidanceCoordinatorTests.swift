//
//  FirstRunGuidanceCoordinatorTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct FirstRunGuidanceCoordinatorTests {

    @Test func workoutTips_requireZeroCompletedSessions() {
        var snapshot = FirstRunGuidanceSnapshot.idle
        snapshot.completedSessionCount = 0
        #expect(FirstRunGuidanceCoordinator.workoutSequenceTip(snapshot) == .startFirstWorkout)

        snapshot.completedSessionCount = 1
        #expect(FirstRunGuidanceCoordinator.workoutSequenceTip(snapshot) == nil)
        #expect(FirstRunGuidanceCoordinator.activeTip(snapshot) == .homeTab)
    }

    @Test func tips_waitUntilOnboardingCloses() {
        var snapshot = FirstRunGuidanceSnapshot.idle
        snapshot.onboardingPresented = true
        #expect(FirstRunGuidanceCoordinator.activeTip(snapshot) == nil)

        snapshot.onboardingPresented = false
        snapshot.hasCompletedOnboarding = false
        #expect(FirstRunGuidanceCoordinator.activeTip(snapshot) == nil)

        snapshot.hasCompletedOnboarding = true
        #expect(FirstRunGuidanceCoordinator.activeTip(snapshot) == .startFirstWorkout)
    }

    @Test func tips_waitUntilPostOnboardingSheetCloses() {
        var snapshot = FirstRunGuidanceSnapshot.idle
        snapshot.blockingSheetPresented = true
        #expect(FirstRunGuidanceCoordinator.activeTip(snapshot) == nil)

        snapshot.blockingSheetPresented = false
        #expect(FirstRunGuidanceCoordinator.activeTip(snapshot) == .startFirstWorkout)
    }

    @Test func workoutSequence_ordersStartThenSetThenRestThenFinish() {
        var snapshot = FirstRunGuidanceSnapshot.idle
        #expect(FirstRunGuidanceCoordinator.activeTip(snapshot) == .startFirstWorkout)

        snapshot.todayStartVisible = false
        snapshot.workoutStarted = true
        snapshot.workoutInProgress = true
        #expect(FirstRunGuidanceCoordinator.activeTip(snapshot) == .logFirstSet)

        snapshot.firstSetLogged = true
        snapshot.restBarPresented = true
        #expect(FirstRunGuidanceCoordinator.activeTip(snapshot) == .restBar)

        snapshot.restStepCompleted = true
        snapshot.restBarPresented = true
        #expect(FirstRunGuidanceCoordinator.activeTip(snapshot) == .finishWorkout)
    }

    @Test func workoutSequence_doesNotSkipAhead() {
        var snapshot = FirstRunGuidanceSnapshot.idle
        snapshot.workoutStarted = true
        snapshot.workoutInProgress = true
        snapshot.firstSetLogged = false
        #expect(FirstRunGuidanceCoordinator.workoutSequenceTip(snapshot) != .restBar)
        #expect(FirstRunGuidanceCoordinator.workoutSequenceTip(snapshot) != .finishWorkout)

        snapshot.firstSetLogged = true
        snapshot.restBarPresented = true
        snapshot.restStepCompleted = false
        #expect(FirstRunGuidanceCoordinator.workoutSequenceTip(snapshot) != .finishWorkout)
        #expect(FirstRunWorkoutStep.start < FirstRunWorkoutStep.logSet)
        #expect(FirstRunWorkoutStep.logSet < FirstRunWorkoutStep.restBar)
        #expect(FirstRunWorkoutStep.restBar < FirstRunWorkoutStep.finish)
    }

    @Test func paywall_suppressesTip() {
        var snapshot = FirstRunGuidanceSnapshot.idle
        snapshot.paywallPresented = true
        #expect(FirstRunGuidanceCoordinator.activeTip(snapshot) == nil)
    }

    @Test func reviewPrompt_suppressesTip() {
        var snapshot = FirstRunGuidanceSnapshot.idle
        snapshot.reviewPromptPresented = true
        #expect(FirstRunGuidanceCoordinator.activeTip(snapshot) == nil)
    }

    @Test func toast_suppressesTip() {
        var snapshot = FirstRunGuidanceSnapshot.idle
        snapshot.toastVisible = true
        #expect(FirstRunGuidanceCoordinator.activeTip(snapshot) == nil)
    }

    @Test func blockingSheet_suppressesTip() {
        var snapshot = FirstRunGuidanceSnapshot.idle
        snapshot.blockingSheetPresented = true
        #expect(FirstRunGuidanceCoordinator.activeTip(snapshot) == nil)
    }

    @Test func dismissedStartTip_allowsHomeTabTip() {
        var snapshot = FirstRunGuidanceSnapshot.idle
        snapshot.dismissedTipIDs = [FirstRunTipID.startFirstWorkout.rawValue]
        #expect(FirstRunGuidanceCoordinator.activeTip(snapshot) == .homeTab)
    }

    @Test func discardedEmptyWorkout_restoresStartTip() {
        var snapshot = FirstRunGuidanceSnapshot.idle
        snapshot.workoutInProgress = false
        snapshot.workoutStarted = false
        snapshot.todayStartVisible = true
        snapshot.currentTab = .home
        #expect(FirstRunGuidanceCoordinator.activeTip(snapshot) == .startFirstWorkout)
    }

    @Test func restTip_waitsUntilRestBarIsPresented() {
        var snapshot = FirstRunGuidanceSnapshot.idle
        snapshot.workoutStarted = true
        snapshot.workoutInProgress = true
        snapshot.firstSetLogged = true
        snapshot.restBarPresented = false
        snapshot.restStepCompleted = false
        #expect(FirstRunGuidanceCoordinator.workoutSequenceTip(snapshot) == .finishWorkout)

        snapshot.restBarPresented = true
        #expect(FirstRunGuidanceCoordinator.workoutSequenceTip(snapshot) == .restBar)
    }

    @Test func tabTips_showOncePerTabWhenWorkoutSequenceIsIdle() {
        var snapshot = FirstRunGuidanceSnapshot.idle
        snapshot.todayStartVisible = false
        snapshot.currentTab = .plan
        #expect(FirstRunGuidanceCoordinator.activeTip(snapshot) == .planTab)

        snapshot.currentTab = .history
        #expect(FirstRunGuidanceCoordinator.activeTip(snapshot) == .historyTab)

        snapshot.currentTab = .coach
        #expect(FirstRunGuidanceCoordinator.activeTip(snapshot) == .coachTab)

        snapshot.currentTab = .more
        #expect(FirstRunGuidanceCoordinator.activeTip(snapshot) == .moreTab)
    }

    @Test func checklistPlanCopy_usesBuildAProgramName() {
        #expect(FirstRunGuidanceCopy.checklistPlan == "Try Plan / Build a program")
        #expect(FirstRunGuidanceCopy.planTabMessage.contains("Build a program"))
    }

    @Test func checklist_hidesWhenRequiredItemsCompleteOrDismissed() {
        var state = GettingStartedChecklistState.fresh
        #expect(state.isVisible)

        state = GettingStartedChecklistPolicy.applyingProgress(
            to: state,
            workoutStarted: true,
            firstSetLogged: true,
            completedSessionCount: 1,
            openedPlan: true,
            triedRampIn: false
        )
        #expect(state.requiredItemsComplete)
        #expect(!state.isVisible)
        #expect(!state.triedRampIn)

        var dismissed = GettingStartedChecklistState.fresh
        dismissed.dismissed = true
        #expect(!dismissed.isVisible)
    }

    @Test @MainActor func replayTips_resetsChecklistAndDismissedTips() {
        let suite = UserDefaults(suiteName: "fitlog.tests.replay-tips.\(UUID().uuidString)")!
        let prefs = UserPreferences(defaults: suite)
        prefs.gettingStartedChecklistDismissed = true
        prefs.gettingStartedStartedWorkout = true
        prefs.gettingStartedLoggedSet = true
        prefs.gettingStartedFinishedWorkout = true
        prefs.gettingStartedTriedPlan = true
        prefs.gettingStartedTriedRampIn = true
        prefs.dismissFirstRunTip(.homeTab)

        let model = FirstRunGuidanceModel()
        model.replayTips(preferences: prefs)

        #expect(!prefs.gettingStartedChecklistDismissed)
        #expect(!prefs.gettingStartedStartedWorkout)
        #expect(!prefs.gettingStartedLoggedSet)
        #expect(!prefs.gettingStartedFinishedWorkout)
        #expect(!prefs.gettingStartedTriedPlan)
        #expect(!prefs.gettingStartedTriedRampIn)
        #expect(prefs.dismissedFirstRunTipIDs.isEmpty)
        #expect(prefs.gettingStartedChecklistState.isVisible)
    }

    @Test @MainActor func refresh_doesNotCompleteRestStepBeforeRestAppears() {
        let suite = UserDefaults(suiteName: "fitlog.tests.rest-step.\(UUID().uuidString)")!
        let prefs = UserPreferences(defaults: suite)
        prefs.markOnboardingComplete()
        let model = FirstRunGuidanceModel()

        refresh(model, preferences: prefs, workoutInProgress: true, loggedSetCount: 1, restBarPresented: false)
        #expect(!prefs.gettingStartedRestStepCompleted)
        #expect(model.snapshot.restStepCompleted == false)

        refresh(model, preferences: prefs, workoutInProgress: true, loggedSetCount: 1, restBarPresented: true)
        #expect(!prefs.gettingStartedRestStepCompleted)
        #expect(FirstRunGuidanceCoordinator.activeTip(model.snapshot) == .restBar)

        refresh(model, preferences: prefs, workoutInProgress: true, loggedSetCount: 1, restBarPresented: false)
        #expect(prefs.gettingStartedRestStepCompleted)
        #expect(FirstRunGuidanceCoordinator.activeTip(model.snapshot) == .finishWorkout)
    }

    @Test @MainActor func refresh_restoresStartTipAfterDiscardedWorkout() {
        let suite = UserDefaults(suiteName: "fitlog.tests.discard-start.\(UUID().uuidString)")!
        let prefs = UserPreferences(defaults: suite)
        prefs.markOnboardingComplete()
        let model = FirstRunGuidanceModel()

        refresh(model, preferences: prefs, workoutInProgress: true, loggedSetCount: 0, restBarPresented: false)
        #expect(prefs.gettingStartedStartedWorkout)
        #expect(FirstRunGuidanceCoordinator.workoutSequenceTip(model.snapshot) == .logFirstSet)

        refresh(model, preferences: prefs, workoutInProgress: false, loggedSetCount: 0, restBarPresented: false)
        #expect(!prefs.gettingStartedStartedWorkout)
        #expect(model.snapshot.workoutStarted == false)
        #expect(FirstRunGuidanceCoordinator.activeTip(model.snapshot) == .startFirstWorkout)
    }

    @Test @MainActor func replayTips_refreshesLiveWorkoutState() {
        let suite = UserDefaults(suiteName: "fitlog.tests.replay-live.\(UUID().uuidString)")!
        let prefs = UserPreferences(defaults: suite)
        prefs.markOnboardingComplete()
        let model = FirstRunGuidanceModel()

        refresh(model, preferences: prefs, workoutInProgress: true, loggedSetCount: 1, restBarPresented: false)
        model.replayTips(preferences: prefs)

        #expect(model.snapshot.workoutInProgress)
        #expect(model.snapshot.firstSetLogged)
        #expect(FirstRunGuidanceCoordinator.activeTip(model.snapshot) == .finishWorkout)
    }

    @MainActor
    private func refresh(
        _ model: FirstRunGuidanceModel,
        preferences: UserPreferences,
        workoutInProgress: Bool,
        loggedSetCount: Int,
        restBarPresented: Bool
    ) {
        model.refresh(
            preferences: preferences,
            completedSessionCount: 0,
            workoutInProgress: workoutInProgress,
            loggedSetCount: loggedSetCount,
            restBarPresented: restBarPresented,
            onboardingPresented: false,
            paywallPresented: false,
            toastVisible: false,
            currentTab: .home,
            todayStartVisible: true,
            rampInActive: false
        )
    }
}

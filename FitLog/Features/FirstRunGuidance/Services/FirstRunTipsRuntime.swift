//
//  FirstRunTipsRuntime.swift
//  FitLog
//
//  TipKit configuration, event donation, and Replay tips reset.
//

import Foundation
import TipKit

enum FirstRunTipsRuntime {
    private static var didConfigure = false
    private static let generationKey = "fitlog.firstRun.tipsGeneration"
    private static let pendingDatastoreResetKey = "fitlog.firstRun.pendingTipKitReset"

    /// Bumped on Replay tips so TipKit treats the walkthrough as a new set of tips.
    /// `Tips.resetDatastore()` must run before `Tips.configure(_:)`.
    static var generation: Int {
        UserDefaults.standard.integer(forKey: generationKey)
    }

    static func configureIfNeeded() {
        guard !didConfigure else { return }
        if UserDefaults.standard.bool(forKey: pendingDatastoreResetKey) {
            try? Tips.resetDatastore()
            UserDefaults.standard.set(false, forKey: pendingDatastoreResetKey)
        }
        do {
            try Tips.configure([
                .displayFrequency(.immediate),
                .datastoreLocation(.applicationDefault)
            ])
            didConfigure = true
        } catch {
            didConfigure = false
        }
        if FitLogUITestLaunch.isActive {
            Tips.hideAllTipsForTesting()
        }
    }

    /// Replay tips: queue a pre-configure datastore reset, bump tip IDs, and clear eligibility.
    static func resetDatastoreAndReconfigure() {
        UserDefaults.standard.set(true, forKey: pendingDatastoreResetKey)
        UserDefaults.standard.set(generation + 1, forKey: generationKey)
        FirstRunStartWorkoutTip.isEligible = false
        FirstRunLogSetTip.isEligible = false
        FirstRunRestBarTip.isEligible = false
        FirstRunFinishWorkoutTip.isEligible = false
        FirstRunHomeTabTip.isEligible = false
        FirstRunPlanTabTip.isEligible = false
        FirstRunHistoryTabTip.isEligible = false
        FirstRunCoachTabTip.isEligible = false
        FirstRunMoreTabTip.isEligible = false
        FirstRunStartWorkoutTip.workoutStarted = false
        FirstRunLogSetTip.workoutStarted = false
        FirstRunLogSetTip.firstSetLogged = false
        FirstRunRestBarTip.firstSetLogged = false
        FirstRunRestBarTip.restBarSeen = false
        FirstRunFinishWorkoutTip.firstSetLogged = false
        FirstRunFinishWorkoutTip.workoutFinished = false
    }

    static func donateWorkoutStarted() {
        Task { await FirstRunTipEvents.workoutStarted.donate() }
    }

    static func donateFirstSetLogged() {
        Task { await FirstRunTipEvents.firstSetLogged.donate() }
    }

    static func donateRestBarSeen() {
        Task { await FirstRunTipEvents.restBarSeen.donate() }
    }

    static func donateWorkoutFinished() {
        Task { await FirstRunTipEvents.workoutFinished.donate() }
    }

    static func syncEligibility(activeTip: FirstRunTipID?) {
        FirstRunStartWorkoutTip.isEligible = activeTip == .startFirstWorkout
        FirstRunLogSetTip.isEligible = activeTip == .logFirstSet
        FirstRunRestBarTip.isEligible = activeTip == .restBar
        FirstRunFinishWorkoutTip.isEligible = activeTip == .finishWorkout
        FirstRunHomeTabTip.isEligible = activeTip == .homeTab
        FirstRunPlanTabTip.isEligible = activeTip == .planTab
        FirstRunHistoryTabTip.isEligible = activeTip == .historyTab
        FirstRunCoachTabTip.isEligible = activeTip == .coachTab
        FirstRunMoreTabTip.isEligible = activeTip == .moreTab
    }

    static func syncSequenceParameters(
        workoutStarted: Bool,
        firstSetLogged: Bool,
        restBarSeen: Bool,
        workoutFinished: Bool
    ) {
        FirstRunStartWorkoutTip.workoutStarted = workoutStarted
        FirstRunLogSetTip.workoutStarted = workoutStarted
        FirstRunLogSetTip.firstSetLogged = firstSetLogged
        FirstRunRestBarTip.firstSetLogged = firstSetLogged
        FirstRunRestBarTip.restBarSeen = restBarSeen
        FirstRunFinishWorkoutTip.firstSetLogged = firstSetLogged
        FirstRunFinishWorkoutTip.workoutFinished = workoutFinished
    }
}

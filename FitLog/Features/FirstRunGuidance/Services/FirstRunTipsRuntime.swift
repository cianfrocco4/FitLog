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
    private static let pendingResetKey = "fitlog.tipkit.pendingReset"

    static func configureIfNeeded() {
        guard !didConfigure else { return }
        // Apple requires resetDatastore() before configure(_:).
        if UserDefaults.standard.bool(forKey: pendingResetKey) {
            try? Tips.resetDatastore()
            UserDefaults.standard.set(false, forKey: pendingResetKey)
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

    /// Replay tips: queue a datastore reset for the next launch (TipKit can only
    /// reset before configure), try an in-session reset, and clear eligibility.
    static func resetDatastoreAndReconfigure() {
        UserDefaults.standard.set(true, forKey: pendingResetKey)
        try? Tips.resetDatastore()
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

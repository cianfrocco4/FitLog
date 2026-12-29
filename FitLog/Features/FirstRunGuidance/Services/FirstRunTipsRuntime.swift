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

    static func configureIfNeeded() {
        guard !didConfigure else { return }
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

    /// Replay tips: reset TipKit, configure again, and clear in-memory eligibility.
    static func resetDatastoreAndReconfigure() {
        try? Tips.resetDatastore()
        didConfigure = false
        configureIfNeeded()
        FirstRunStartWorkoutTip.isEligible = false
        FirstRunLogSetTip.isEligible = false
        FirstRunRestBarTip.isEligible = false
        FirstRunFinishWorkoutTip.isEligible = false
        FirstRunHomeTabTip.isEligible = false
        FirstRunPlanTabTip.isEligible = false
        FirstRunHistoryTabTip.isEligible = false
        FirstRunCoachTabTip.isEligible = false
        FirstRunMoreTabTip.isEligible = false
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
}

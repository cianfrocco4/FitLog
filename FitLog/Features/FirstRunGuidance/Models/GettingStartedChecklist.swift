//
//  GettingStartedChecklist.swift
//  FitLog
//
//  Home Getting started checklist. Persistence lives in UserPreferences.
//

import Foundation

enum GettingStartedChecklistItem: String, Equatable, Sendable, CaseIterable, Identifiable {
    case startWorkout
    case logSet
    case restTimer
    case finishWorkout
    case tryPlan
    case rampIn

    var id: String { rawValue }

    var isOptional: Bool { self == .rampIn }

    var title: String {
        switch self {
        case .startWorkout: return FirstRunGuidanceCopy.checklistStart
        case .logSet: return FirstRunGuidanceCopy.checklistLogSet
        case .restTimer: return FirstRunGuidanceCopy.checklistRest
        case .finishWorkout: return FirstRunGuidanceCopy.checklistFinish
        case .tryPlan: return FirstRunGuidanceCopy.checklistPlan
        case .rampIn: return FirstRunGuidanceCopy.checklistRampIn
        }
    }

    var detail: String? {
        switch self {
        case .restTimer: return FirstRunGuidanceCopy.checklistRestDetail
        case .rampIn: return FirstRunGuidanceCopy.checklistRampInDetail
        case .startWorkout, .logSet, .finishWorkout, .tryPlan: return nil
        }
    }
}

struct GettingStartedChecklistState: Equatable, Sendable {
    var dismissed: Bool
    var startedWorkout: Bool
    var loggedSet: Bool
    var restCompleted: Bool
    var finishedWorkout: Bool
    var triedPlan: Bool
    var triedRampIn: Bool

    static let fresh = GettingStartedChecklistState(
        dismissed: false,
        startedWorkout: false,
        loggedSet: false,
        restCompleted: false,
        finishedWorkout: false,
        triedPlan: false,
        triedRampIn: false
    )

    func isComplete(_ item: GettingStartedChecklistItem) -> Bool {
        switch item {
        case .startWorkout: return startedWorkout
        case .logSet: return loggedSet
        case .restTimer: return restCompleted
        case .finishWorkout: return finishedWorkout
        case .tryPlan: return triedPlan
        case .rampIn: return triedRampIn
        }
    }

    var requiredItemsComplete: Bool {
        startedWorkout && loggedSet && restCompleted && finishedWorkout && triedPlan
    }

    /// Visible until the user dismisses it or every required item is done.
    /// The optional Ramp-in row does not keep the card on screen.
    var isVisible: Bool {
        !dismissed && !requiredItemsComplete
    }
}

enum GettingStartedChecklistPolicy {
    static func applyingProgress(
        to state: GettingStartedChecklistState,
        workoutStarted: Bool,
        firstSetLogged: Bool,
        restStepCompleted: Bool,
        completedSessionCount: Int,
        openedPlan: Bool,
        triedRampIn: Bool
    ) -> GettingStartedChecklistState {
        var next = state
        if workoutStarted || completedSessionCount > 0 {
            next.startedWorkout = true
        }
        if firstSetLogged || completedSessionCount > 0 {
            next.loggedSet = true
        }
        // Rest matches the TipKit step. Finishing still counts so skip-rest
        // and pre-ship users do not get Getting started back.
        if restStepCompleted || completedSessionCount > 0 {
            next.restCompleted = true
        }
        if completedSessionCount > 0 {
            next.finishedWorkout = true
        }
        if openedPlan {
            next.triedPlan = true
        }
        if triedRampIn {
            next.triedRampIn = true
        }
        return next
    }
}

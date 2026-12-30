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
    case finishWorkout
    case openHistory
    case tryPlan
    case rampIn

    var id: String { rawValue }

    var isOptional: Bool { self == .rampIn }

    var title: String {
        switch self {
        case .startWorkout: return FirstRunGuidanceCopy.checklistStart
        case .logSet: return FirstRunGuidanceCopy.checklistLogSet
        case .finishWorkout: return FirstRunGuidanceCopy.checklistFinish
        case .openHistory: return FirstRunGuidanceCopy.checklistHistory
        case .tryPlan: return FirstRunGuidanceCopy.checklistPlan
        case .rampIn: return FirstRunGuidanceCopy.checklistRampIn
        }
    }
}

struct GettingStartedChecklistState: Equatable, Sendable {
    var dismissed: Bool
    var startedWorkout: Bool
    var loggedSet: Bool
    var finishedWorkout: Bool
    var openedHistory: Bool
    var triedPlan: Bool
    var triedRampIn: Bool

    static let fresh = GettingStartedChecklistState(
        dismissed: false,
        startedWorkout: false,
        loggedSet: false,
        finishedWorkout: false,
        openedHistory: false,
        triedPlan: false,
        triedRampIn: false
    )

    func isComplete(_ item: GettingStartedChecklistItem) -> Bool {
        switch item {
        case .startWorkout: return startedWorkout
        case .logSet: return loggedSet
        case .finishWorkout: return finishedWorkout
        case .openHistory: return openedHistory
        case .tryPlan: return triedPlan
        case .rampIn: return triedRampIn
        }
    }

    var requiredItemsComplete: Bool {
        startedWorkout && loggedSet && finishedWorkout && openedHistory && triedPlan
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
        completedSessionCount: Int,
        openedHistory: Bool,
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
        if completedSessionCount > 0 {
            next.finishedWorkout = true
        }
        if openedHistory {
            next.openedHistory = true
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

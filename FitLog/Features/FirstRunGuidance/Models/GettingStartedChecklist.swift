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
    case tryPlan
    case tryCoach
    case rampIn

    var id: String { rawValue }

    var isOptional: Bool { self == .rampIn }

    var title: String {
        switch self {
        case .startWorkout: return FirstRunGuidanceCopy.checklistStart
        case .logSet: return FirstRunGuidanceCopy.checklistLogSet
        case .finishWorkout: return FirstRunGuidanceCopy.checklistFinish
        case .tryPlan: return FirstRunGuidanceCopy.checklistPlan
        case .tryCoach: return FirstRunGuidanceCopy.checklistCoach
        case .rampIn: return FirstRunGuidanceCopy.checklistRampIn
        }
    }

    var detail: String? {
        switch self {
        case .tryCoach: return FirstRunGuidanceCopy.checklistCoachDetail
        case .rampIn: return FirstRunGuidanceCopy.checklistRampInDetail
        default: return nil
        }
    }
}

struct GettingStartedChecklistState: Equatable, Sendable {
    var dismissed: Bool
    var startedWorkout: Bool
    var loggedSet: Bool
    var finishedWorkout: Bool
    var triedPlan: Bool
    var openedCoach: Bool
    var triedRampIn: Bool

    static let fresh = GettingStartedChecklistState(
        dismissed: false,
        startedWorkout: false,
        loggedSet: false,
        finishedWorkout: false,
        triedPlan: false,
        openedCoach: false,
        triedRampIn: false
    )

    func isComplete(_ item: GettingStartedChecklistItem) -> Bool {
        switch item {
        case .startWorkout: return startedWorkout
        case .logSet: return loggedSet
        case .finishWorkout: return finishedWorkout
        case .tryPlan: return triedPlan
        case .tryCoach: return openedCoach
        case .rampIn: return triedRampIn
        }
    }

    var requiredItemsComplete: Bool {
        startedWorkout && loggedSet && finishedWorkout && triedPlan && openedCoach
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
        openedPlan: Bool,
        openedCoach: Bool,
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
        if openedPlan {
            next.triedPlan = true
        }
        if openedCoach {
            next.openedCoach = true
        }
        if triedRampIn {
            next.triedRampIn = true
        }
        return next
    }
}

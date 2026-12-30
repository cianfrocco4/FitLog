//
//  ActiveWorkoutAutoDoneUndoQueue.swift
//  FitLog
//
//  The bottom toast shows one undo at a time. Auto-done must not replace an active set undo.
//

import Foundation

enum ActiveWorkoutAutoDoneUndoQueue {
    enum DeferredFlushAction: Equatable {
        case none
        case wait
        case discard
        case present
    }

    static func shouldDeferForActiveSetUndo(pendingSetUndoPresent: Bool) -> Bool {
        pendingSetUndoPresent
    }

    /// Deferred **Marked done** applies only while the exercise stays completed and the set that triggered it still exists.
    static func shouldStillOfferDeferredAutoDoneUndo(
        exerciseIsCompleted: Bool,
        triggeringLoggedSetStillPresent: Bool
    ) -> Bool {
        exerciseIsCompleted && triggeringLoggedSetStillPresent
    }

    /// Decide whether a deferred Marked done toast should stay queued, be dropped, or appear.
    static func deferredFlushAction(
        hasDeferredAutoDone: Bool,
        pendingSetUndoPresent: Bool,
        pendingAutoDoneUndoPresent: Bool,
        deferredAutoDoneStillApplies: Bool
    ) -> DeferredFlushAction {
        guard hasDeferredAutoDone else { return .none }
        if pendingSetUndoPresent || pendingAutoDoneUndoPresent {
            return .wait
        }
        return deferredAutoDoneStillApplies ? .present : .discard
    }
}
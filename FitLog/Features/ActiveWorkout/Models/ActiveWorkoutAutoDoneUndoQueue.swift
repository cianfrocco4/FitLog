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

    struct DeferredEntry: Equatable, Sendable {
        let exerciseId: UUID
        let triggeringLoggedSetId: UUID?
    }

    static func shouldDeferForActiveSetUndo(pendingSetUndoPresent: Bool) -> Bool {
        pendingSetUndoPresent
    }

    /// FIFO queue for deferred Marked done toasts (single bottom snackbar slot).
    static func enqueueDeferred(_ queue: [DeferredEntry], entry: DeferredEntry) -> [DeferredEntry] {
        queue + [entry]
    }

    /// Drops entries that no longer qualify while preserving FIFO order.
    static func pruningStaleDeferred(
        _ queue: [DeferredEntry],
        isStillValid: (DeferredEntry) -> Bool
    ) -> [DeferredEntry] {
        queue.filter(isStillValid)
    }

    /// Deferred **Marked done** applies only while the exercise stays completed and the set that triggered it still exists.
    static func shouldStillOfferDeferredAutoDoneUndo(
        exerciseIsCompleted: Bool,
        triggeringLoggedSetStillPresent: Bool
    ) -> Bool {
        exerciseIsCompleted && triggeringLoggedSetStillPresent
    }

    /// After swipe-deleting the auto-done triggering set, revert completion when prescribed work is no longer met.
    static func shouldRevertAutoDoneAfterTriggeringSetRemoved(
        exerciseIsCompleted: Bool,
        workingSetCount: Int,
        recommendedSets: Int,
        deletedSetWasAutoDoneTrigger: Bool
    ) -> Bool {
        guard exerciseIsCompleted, deletedSetWasAutoDoneTrigger else { return false }
        guard recommendedSets > 0 else { return false }
        return workingSetCount < recommendedSets
    }

    /// Decide whether the head of the deferred FIFO should stay queued, be dropped, or appear.
    static func deferredFlushAction(
        deferredQueueCount: Int,
        pendingSetUndoPresent: Bool,
        pendingAutoDoneUndoPresent: Bool,
        headDeferredStillApplies: Bool
    ) -> DeferredFlushAction {
        guard deferredQueueCount > 0 else { return .none }
        if pendingSetUndoPresent || pendingAutoDoneUndoPresent {
            return .wait
        }
        return headDeferredStillApplies ? .present : .discard
    }
}
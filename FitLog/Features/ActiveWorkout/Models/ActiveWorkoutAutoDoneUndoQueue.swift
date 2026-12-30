//
//  ActiveWorkoutAutoDoneUndoQueue.swift
//  FitLog
//
//  The bottom toast shows one undo at a time. Auto-done must not replace an active set undo.
//

import Foundation

enum ActiveWorkoutAutoDoneUndoQueue {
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
}
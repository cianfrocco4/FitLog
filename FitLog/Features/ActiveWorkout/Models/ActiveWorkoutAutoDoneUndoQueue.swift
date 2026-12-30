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
}
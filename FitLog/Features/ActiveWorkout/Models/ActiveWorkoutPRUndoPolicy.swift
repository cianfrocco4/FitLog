//
//  ActiveWorkoutPRUndoPolicy.swift
//  FitLog
//
//  Undo should dismiss a PR celebration only when it reverses the set
//  that produced the visible record.
//

import Foundation

enum ActiveWorkoutPRUndoPolicy {
    static func shouldClearCelebration(
        undoSetId: UUID,
        celebratedSetId: UUID?
    ) -> Bool {
        guard let celebratedSetId else { return false }
        return undoSetId == celebratedSetId
    }
}

//
//  ActiveWorkoutExerciseAutoDoneCopy.swift
//  FitLog
//
//  Bottom snackbar copy when auto-done marks an exercise complete.
//

import Foundation

enum ActiveWorkoutExerciseAutoDoneCopy {
    static let markedDoneTitle = "Marked done"
}

enum ActiveWorkoutBottomUndoToast {
    /// Single bottom slot: newer set undo replaces a visible auto-done toast; auto-done replaces set undo when it fires.
    static func resolvedTitle(setUndoTitle: String?, showsAutoDoneUndo: Bool) -> String? {
        if let trimmed = setUndoTitle?.trimmingCharacters(in: .whitespacesAndNewlines),
           !trimmed.isEmpty {
            return trimmed
        }
        if showsAutoDoneUndo { return ActiveWorkoutExerciseAutoDoneCopy.markedDoneTitle }
        return nil
    }
}
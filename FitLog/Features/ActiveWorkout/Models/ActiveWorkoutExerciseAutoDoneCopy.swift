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
    /// Auto-done undo occupies the single bottom snackbar slot and replaces any visible set undo.
    static func resolvedTitle(setUndoTitle: String?, showsAutoDoneUndo: Bool) -> String? {
        if showsAutoDoneUndo { return ActiveWorkoutExerciseAutoDoneCopy.markedDoneTitle }
        guard let trimmed = setUndoTitle?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty
        else { return nil }
        return trimmed
    }
}
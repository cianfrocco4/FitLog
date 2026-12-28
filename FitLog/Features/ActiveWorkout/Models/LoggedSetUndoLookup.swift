//
//  LoggedSetUndoLookup.swift
//  FitLog
//
//  Resolves a logged set by identity so Undo cannot delete a shifted index.
//

import Foundation

enum LoggedSetUndoLookup {
    static func location(
        of setId: UUID,
        in logs: [ExerciseLog]
    ) -> (exerciseIndex: Int, setIndex: Int)? {
        for (exerciseIndex, log) in logs.enumerated() {
            if let setIndex = log.loggedSets.firstIndex(where: { $0.id == setId }) {
                return (exerciseIndex, setIndex)
            }
        }
        return nil
    }
}

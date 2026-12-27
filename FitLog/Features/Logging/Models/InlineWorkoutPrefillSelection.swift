//
//  InlineWorkoutPrefillSelection.swift
//  FitLog
//
//  Pure previous-session set matching for inline weight/reps prefill.
//  Warm-ups align with prior warm-ups; working sets align with prior
//  working sets. Extra sets fall back to the last prior set of that class.
//

import Foundation

enum InlineWorkoutPrefillSelection {
    /// Matching previous-session set for the upcoming 0-based set index.
    ///
    /// Uses the same warm-up / working alignment as the Prev column. When
    /// the upcoming index is past the last aligned prior set, the last prior
    /// set of that class is returned.
    static func priorSet(
        upcomingSetIndex: Int,
        priorSessionSets: [LoggedSet],
        currentSets: [LoggedSet] = [],
        upcomingSetType: ExerciseSetType = .working
    ) -> LoggedSet? {
        if let aligned = PreviousSetColumnLookup.matchingPreviousSet(
            setIndex: upcomingSetIndex,
            currentSets: currentSets,
            previousSets: priorSessionSets,
            upcomingSetType: upcomingSetType
        ) {
            return aligned
        }

        let strengthSets = priorSessionSets.filter { !$0.isCardioEntry }
        guard !strengthSets.isEmpty else { return nil }

        let matchingClass = strengthSets.filter { set in
            upcomingSetType == .warmup ? set.setType == .warmup : set.setType != .warmup
        }
        return matchingClass.last ?? strengthSets.last
    }
}

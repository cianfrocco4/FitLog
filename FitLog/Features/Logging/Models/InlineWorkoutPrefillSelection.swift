//
//  InlineWorkoutPrefillSelection.swift
//  FitLog
//
//  Pure previous-session set matching for inline weight/reps prefill.
//  Warm-ups copy prior warm-ups; working sets copy prior working sets.
//  Extra sets fall back to the last prior set of the same alignment class.
//

import Foundation

enum InlineWorkoutPrefillSelection {
    /// Matching previous-session set for the upcoming set.
    ///
    /// Cardio entries are ignored. When `currentSets` is provided, alignment
    /// follows `PreviousSetColumnLookup` so the inline fields match the Prev
    /// column. Index-only callers still match by aligned slot. Extra sets fall
    /// back to the last matching prior set.
    static func priorSet(
        upcomingSetIndex: Int,
        priorSessionSets: [LoggedSet],
        currentSets: [LoggedSet] = [],
        upcomingSetType: ExerciseSetType = .working
    ) -> LoggedSet? {
        let strengthSets = priorSessionSets.filter { !$0.isCardioEntry }
        guard !strengthSets.isEmpty else { return nil }

        let alignedPrevious = strengthSets.filter { set in
            upcomingSetType == .warmup ? set.setType == .warmup : set.setType != .warmup
        }
        let pool = alignedPrevious.isEmpty ? strengthSets : alignedPrevious

        if currentSets.isEmpty {
            if upcomingSetIndex >= 0, pool.indices.contains(upcomingSetIndex) {
                return pool[upcomingSetIndex]
            }
            return pool.last
        }

        if let matched = PreviousSetColumnLookup.matchingPreviousSet(
            setIndex: upcomingSetIndex,
            currentSets: currentSets,
            previousSets: priorSessionSets,
            upcomingSetType: upcomingSetType
        ) {
            return matched
        }

        return pool.last
    }
}

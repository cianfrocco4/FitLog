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
    /// True when a prior or current row can seed inline weight/reps.
    ///
    /// Cardio metrics mark a row as cardio. Steady-state and interval set types
    /// are also excluded so a cardio segment without persisted metrics cannot
    /// occupy a strength prefill slot.
    static func isStrengthPrefillCandidate(_ set: LoggedSet) -> Bool {
        guard !set.isCardioEntry else { return false }
        switch set.setType {
        case .intervalWork, .intervalRest, .steadyState:
            return false
        case .working, .warmup, .dropSet, .failure, .timed, .amrap:
            return true
        }
    }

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
        let strengthSets = priorSessionSets.filter(isStrengthPrefillCandidate)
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

        let strengthCurrentSets = currentSets.filter(isStrengthPrefillCandidate)
        // `upcomingSetIndex` still counts cardio rows. The lookup fallback uses
        // this index when last session never used the upcoming set class, so it
        // must be the upcoming slot in the strength-only current list.
        let lookupIndex = strengthCurrentSets.count
        if let matched = PreviousSetColumnLookup.matchingPreviousSet(
            setIndex: lookupIndex,
            currentSets: strengthCurrentSets,
            previousSets: strengthSets,
            upcomingSetType: upcomingSetType
        ) {
            return matched
        }

        return pool.last
    }
}

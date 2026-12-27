//
//  InlineWorkoutPrefillSelection.swift
//  FitLog
//
//  Pure previous-session set matching for inline weight/reps prefill.
//  Set N copies prior Set N; extra sets fall back to the last prior set.
//

import Foundation

enum InlineWorkoutPrefillSelection {
    /// Matching previous-session set for the upcoming 0-based set index.
    ///
    /// Cardio entries are ignored. When `upcomingSetIndex` is past the last
    /// prior strength set, the last prior set is returned.
    static func priorSet(
        upcomingSetIndex: Int,
        priorSessionSets: [LoggedSet]
    ) -> LoggedSet? {
        let strengthSets = priorSessionSets.filter { !$0.isCardioEntry }
        guard !strengthSets.isEmpty else { return nil }
        if upcomingSetIndex >= 0, strengthSets.indices.contains(upcomingSetIndex) {
            return strengthSets[upcomingSetIndex]
        }
        return strengthSets.last
    }
}

//
//  HistoryShareSummaryAvailability.swift
//  FitLog
//
//  History can reopen the #252 story-card share after Workout Complete is dismissed.
//  Empty, in-progress, and warm-up-only sessions stay quiet.
//

import Foundation

enum HistoryShareSummaryAvailability {
    /// Completed sessions with working, timed, or cardio work can share a story card.
    static func canShare(_ session: WorkoutSession) -> Bool {
        guard session.isCompleted else { return false }
        return publishedSetCount(session) > 0
    }

    /// Matches the story card: working + timed holds + cardio segments. Warm-ups and interval rest do not count.
    static func publishedSetCount(_ session: WorkoutSession) -> Int {
        let sets = session.exerciseLogs.flatMap(\.loggedSets)
        let working = sets.filter(\.countsTowardVolumeTotals).count
        let timed = sets.filter { $0.setType == .timed && $0.cardioMetrics == nil && $0.reps > 0 }.count
        let cardio = sets.filter(\.countsTowardCardioTotals).count
        return working + timed + cardio
    }
}

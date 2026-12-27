//
//  ActiveWorkoutExerciseHistoryPresentation.swift
//  FitLog
//
//  Range vs all-time session lists for the logger History half-sheet.
//

import Foundation

enum ActiveWorkoutExerciseHistoryPresentation {
    /// Free History default: last 30 days versus every completed session.
    static func lists(
        from completedSessions: [WorkoutSession],
        now: Date = Date()
    ) -> (rangeSessions: [WorkoutSession], allSessionsSorted: [WorkoutSession]) {
        let allSessionsSorted = HistoryAggregator.allSessionsSorted(from: completedSessions)
        let rangeSessions = HistoryAggregator.sessionsInDateRange(
            from: completedSessions,
            cutoff: HistoryDayRange.d30.cutoff(from: now)
        )
        return (rangeSessions, allSessionsSorted)
    }
}

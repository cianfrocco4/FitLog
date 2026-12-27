//
//  WorkoutCompletionNavigation.swift
//  FitLog
//
//  Pure helpers for post-workout dismiss choices (History, Done, Coach / paywall).
//

import Foundation

enum WorkoutCompletionDismissKind: Equatable {
    case done
    case viewInHistory
    case askCoach
}

enum WorkoutCompletionNavigation {
    /// One-time post-workout paywall follows Done and View in History.
    /// Ask Coach keeps the Coach route and does not consume the paywall.
    static func shouldOfferPostWorkoutPaywall(after dismiss: WorkoutCompletionDismissKind) -> Bool {
        switch dismiss {
        case .done, .viewInHistory:
            return true
        case .askCoach:
            return false
        }
    }

    /// Review stays off this completion when Done or View in History will present the paywall.
    static func shouldDeferReviewForUpcomingPaywall(after dismiss: WorkoutCompletionDismissKind) -> Bool {
        shouldOfferPostWorkoutPaywall(after: dismiss)
    }

    static func viewInHistoryAccessibilityHint(workoutName: String) -> String {
        "Opens \(workoutName) in History"
    }
}

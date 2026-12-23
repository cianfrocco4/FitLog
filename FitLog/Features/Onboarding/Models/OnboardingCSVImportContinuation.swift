//
//  OnboardingCSVImportContinuation.swift
//  FitLog
//
//  Post-import first-run routing: finish onboarding and land on Home.
//

import Foundation

enum OnboardingCSVImportContinuation {
    static let completionPath: OnboardingCompletionPath = .csvImport
    static let postAction: PostOnboardingRoutineAction = .homeImportedHistory

    /// Imported workouts should replace the empty first-run Home, including rebuilt PRs.
    static func landsOnHomeShowingImportedHistory(
        completedSessionCount: Int,
        libraryWorkoutCount: Int
    ) -> Bool {
        completedSessionCount > 0 && libraryWorkoutCount > 0
    }
}

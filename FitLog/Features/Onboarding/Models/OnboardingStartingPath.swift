//
//  OnboardingStartingPath.swift
//  FitLog
//
//  First-run starting paths used by Day-1 preview generation.
//

import Foundation

enum OnboardingStartingPath: String, CaseIterable, Sendable, Equatable {
    case planWeek = "plan_week"
    case logWorkout = "log_workout"
    case explore
    case csvImport = "csv_import"
    case skip

    /// Paths that persist a ready Day-1 workout and can pin it on the Home hero.
    var persistsReadyDay1Workout: Bool {
        switch self {
        case .planWeek, .logWorkout:
            return true
        case .explore, .csvImport, .skip:
            return false
        }
    }
}

enum OnboardingDay1FinishChoice: String, Sendable, Equatable {
    case startNow
    case later
}

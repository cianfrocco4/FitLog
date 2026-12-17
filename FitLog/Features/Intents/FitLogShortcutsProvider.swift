//
//  FitLogShortcutsProvider.swift
//  FitLog
//
//  App Shortcuts provider for FitLog (Task 30).
//

import Foundation
import AppIntents

struct FitLogShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartWorkoutIntent(),
            phrases: [
                "Start workout in \(.applicationName)",
                "Begin training in \(.applicationName)",
                "Start lifting in \(.applicationName)"
            ],
            shortTitle: "Start Workout",
            systemImageName: "figure.strengthtraining.traditional"
        )
        
        AppShortcut(
            intent: LogSetIntent(),
            phrases: [
                "Log set in \(.applicationName)",
                "Record set in \(.applicationName)"
            ],
            shortTitle: "Log Set",
            systemImageName: "checkmark.circle"
        )
        
        AppShortcut(
            intent: RestTimerIntent(),
            phrases: [
                "Start rest timer in \(.applicationName)",
                "Rest timer in \(.applicationName)"
            ],
            shortTitle: "Rest Timer",
            systemImageName: "timer"
        )

        AppShortcut(
            intent: UseThisExerciseLastIntervalRestTimeIntent(),
            phrases: [
                "Use this exercise last interval rest in \(.applicationName)",
                "Set rest to this exercise last interval rest in \(.applicationName)",
                "Use this lift last interval rest in \(.applicationName)"
            ],
            shortTitle: "Use This Exercise Last Interval Rest Time",
            systemImageName: "clock.arrow.circlepath"
        )

        AppShortcut(
            intent: ThisExerciseLastIntervalRestQueryIntent(),
            phrases: [
                "This exercise last interval rest in \(.applicationName)",
                "What was last interval rest this exercise in \(.applicationName)",
                "Last interval rest this exercise in \(.applicationName)"
            ],
            shortTitle: "This Exercise Last Interval Rest",
            systemImageName: "timer"
        )

        AppShortcut(
            intent: ThisExerciseIntervalRestSetsLoggedQueryIntent(),
            phrases: [
                "This exercise interval rest sets logged in \(.applicationName)",
                "How many interval rest sets this exercise in \(.applicationName)",
                "Interval rest sets logged this exercise in \(.applicationName)"
            ],
            shortTitle: "This Exercise Interval Rest Sets Logged",
            systemImageName: "checkmark.circle"
        )
    }
}

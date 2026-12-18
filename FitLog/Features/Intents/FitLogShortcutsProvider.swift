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
            intent: UsePreviousExerciseLastIntervalRestTimeIntent(),
            phrases: [
                "Use previous exercise last interval rest in \(.applicationName)",
                "Set rest to previous exercise last interval rest in \(.applicationName)",
                "Use previous lift last interval rest in \(.applicationName)"
            ],
            shortTitle: "Use Previous Exercise Last Interval Rest Time",
            systemImageName: "clock.arrow.circlepath"
        )

        AppShortcut(
            intent: PreviousExerciseLastIntervalRestQueryIntent(),
            phrases: [
                "Previous exercise last interval rest in \(.applicationName)",
                "What was last interval rest previous exercise in \(.applicationName)",
                "Last interval rest previous exercise in \(.applicationName)"
            ],
            shortTitle: "Previous Exercise Last Interval Rest",
            systemImageName: "timer"
        )

        AppShortcut(
            intent: PreviousExerciseIntervalRestSetsLoggedQueryIntent(),
            phrases: [
                "Previous exercise interval rest sets logged in \(.applicationName)",
                "How many interval rest sets previous exercise in \(.applicationName)",
                "Interval rest sets logged previous exercise in \(.applicationName)"
            ],
            shortTitle: "Previous Exercise Interval Rest Sets Logged",
            systemImageName: "checkmark.circle"
        )
    }
}

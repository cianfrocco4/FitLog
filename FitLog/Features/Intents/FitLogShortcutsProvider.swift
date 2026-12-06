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
            intent: UsePreviousExerciseLastFailureRestTimeIntent(),
            phrases: [
                "Use previous exercise last failure rest in \(.applicationName)",
                "Set rest to previous exercise last failure rest in \(.applicationName)",
                "Use last lift last failure rest in \(.applicationName)"
            ],
            shortTitle: "Use Previous Exercise Last Failure Rest Time",
            systemImageName: "clock.arrow.circlepath"
        )

        AppShortcut(
            intent: PreviousExerciseLastFailureRestQueryIntent(),
            phrases: [
                "Previous exercise last failure rest in \(.applicationName)",
                "What was last failure rest previous exercise in \(.applicationName)",
                "Last failure rest previous exercise in \(.applicationName)"
            ],
            shortTitle: "Previous Exercise Last Failure Rest",
            systemImageName: "timer"
        )

        AppShortcut(
            intent: PreviousExerciseFailureSetsLoggedQueryIntent(),
            phrases: [
                "Previous exercise failure sets logged in \(.applicationName)",
                "How many failure sets previous exercise in \(.applicationName)",
                "Failure sets logged previous exercise in \(.applicationName)"
            ],
            shortTitle: "Previous Exercise Failure Sets Logged",
            systemImageName: "checkmark.circle"
        )
    }
}

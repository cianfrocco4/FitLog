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
            intent: UseThisExerciseLastFailureRestTimeIntent(),
            phrases: [
                "Use this exercise last failure rest in \(.applicationName)",
                "Set rest to this exercise last failure rest in \(.applicationName)",
                "Use this lift last failure rest in \(.applicationName)"
            ],
            shortTitle: "Use This Exercise Last Failure Rest Time",
            systemImageName: "clock.arrow.circlepath"
        )

        AppShortcut(
            intent: ThisExerciseLastFailureRestQueryIntent(),
            phrases: [
                "This exercise last failure rest in \(.applicationName)",
                "What was last failure rest this exercise in \(.applicationName)",
                "Last failure rest this exercise in \(.applicationName)"
            ],
            shortTitle: "This Exercise Last Failure Rest",
            systemImageName: "timer"
        )

        AppShortcut(
            intent: ThisExerciseFailureSetsLoggedQueryIntent(),
            phrases: [
                "This exercise failure sets logged in \(.applicationName)",
                "How many failure sets this exercise in \(.applicationName)",
                "Failure sets logged this exercise in \(.applicationName)"
            ],
            shortTitle: "This Exercise Failure Sets Logged",
            systemImageName: "checkmark.circle"
        )
    }
}

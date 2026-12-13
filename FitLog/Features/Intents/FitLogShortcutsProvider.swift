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
            intent: UseThisExerciseLastTimedRestTimeIntent(),
            phrases: [
                "Use this exercise last timed rest in \(.applicationName)",
                "Set rest to this exercise last timed rest in \(.applicationName)",
                "Use this lift last timed rest in \(.applicationName)"
            ],
            shortTitle: "Use This Exercise Last Timed Rest Time",
            systemImageName: "clock.arrow.circlepath"
        )

        AppShortcut(
            intent: ThisExerciseLastTimedRestQueryIntent(),
            phrases: [
                "This exercise last timed rest in \(.applicationName)",
                "What was last timed rest this exercise in \(.applicationName)",
                "Last timed rest this exercise in \(.applicationName)"
            ],
            shortTitle: "This Exercise Last Timed Rest",
            systemImageName: "timer"
        )

        AppShortcut(
            intent: ThisExerciseTimedSetsLoggedQueryIntent(),
            phrases: [
                "This exercise timed sets logged in \(.applicationName)",
                "How many timed sets this exercise in \(.applicationName)",
                "Timed sets logged this exercise in \(.applicationName)"
            ],
            shortTitle: "This Exercise Timed Sets Logged",
            systemImageName: "checkmark.circle"
        )
    }
}

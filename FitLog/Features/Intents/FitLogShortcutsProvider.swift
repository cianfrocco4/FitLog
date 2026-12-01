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
            intent: UseThisExerciseLastDropSetRestTimeIntent(),
            phrases: [
                "Use this exercise last drop set rest in \(.applicationName)",
                "Set rest to this exercise last drop set rest in \(.applicationName)",
                "Use this lift last drop set rest in \(.applicationName)"
            ],
            shortTitle: "Use This Exercise Last Drop Set Rest Time",
            systemImageName: "clock.arrow.circlepath"
        )

        AppShortcut(
            intent: ThisExerciseLastDropSetRestQueryIntent(),
            phrases: [
                "This exercise last drop set rest in \(.applicationName)",
                "What was last drop set rest this exercise in \(.applicationName)",
                "Last drop set rest this exercise in \(.applicationName)"
            ],
            shortTitle: "This Exercise Last Drop Set Rest",
            systemImageName: "timer"
        )

        AppShortcut(
            intent: ThisExerciseDropSetsLoggedQueryIntent(),
            phrases: [
                "This exercise drop sets logged in \(.applicationName)",
                "How many drop sets this exercise in \(.applicationName)",
                "Drop sets logged this exercise in \(.applicationName)"
            ],
            shortTitle: "This Exercise Drop Sets Logged",
            systemImageName: "checkmark.circle"
        )
    }
}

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
            intent: UsePreviousExerciseLastDropSetRestTimeIntent(),
            phrases: [
                "Use previous exercise last drop set rest in \(.applicationName)",
                "Set rest to previous exercise last drop set rest in \(.applicationName)",
                "Use last lift last drop set rest in \(.applicationName)"
            ],
            shortTitle: "Use Previous Exercise Last Drop Set Rest Time",
            systemImageName: "clock.arrow.circlepath"
        )

        AppShortcut(
            intent: PreviousExerciseLastDropSetRestQueryIntent(),
            phrases: [
                "Previous exercise last drop set rest in \(.applicationName)",
                "What was last drop set rest previous exercise in \(.applicationName)",
                "Last drop set rest previous exercise in \(.applicationName)"
            ],
            shortTitle: "Previous Exercise Last Drop Set Rest",
            systemImageName: "timer"
        )

        AppShortcut(
            intent: PreviousExerciseDropSetsLoggedQueryIntent(),
            phrases: [
                "Previous exercise drop sets logged in \(.applicationName)",
                "How many drop sets previous exercise in \(.applicationName)",
                "Drop sets logged previous exercise in \(.applicationName)"
            ],
            shortTitle: "Previous Exercise Drop Sets Logged",
            systemImageName: "checkmark.circle"
        )
    }
}

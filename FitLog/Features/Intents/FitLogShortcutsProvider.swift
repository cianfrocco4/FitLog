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
            intent: UseNextExerciseLastDropSetRestTimeIntent(),
            phrases: [
                "Use next exercise last drop set rest in \(.applicationName)",
                "Set rest to next exercise last drop set rest in \(.applicationName)",
                "Use next lift last drop set rest in \(.applicationName)"
            ],
            shortTitle: "Use Next Exercise Last Drop Set Rest Time",
            systemImageName: "clock.arrow.circlepath"
        )

        AppShortcut(
            intent: NextExerciseLastDropSetRestQueryIntent(),
            phrases: [
                "Next exercise last drop set rest in \(.applicationName)",
                "What was last drop set rest next exercise in \(.applicationName)",
                "Last drop set rest next exercise in \(.applicationName)"
            ],
            shortTitle: "Next Exercise Last Drop Set Rest",
            systemImageName: "timer"
        )

        AppShortcut(
            intent: NextExerciseDropSetsLoggedQueryIntent(),
            phrases: [
                "Next exercise drop sets logged in \(.applicationName)",
                "How many drop sets next exercise in \(.applicationName)",
                "Drop sets logged next exercise in \(.applicationName)"
            ],
            shortTitle: "Next Exercise Drop Sets Logged",
            systemImageName: "checkmark.circle"
        )
    }
}

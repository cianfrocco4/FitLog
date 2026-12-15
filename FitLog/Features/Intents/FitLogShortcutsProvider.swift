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
            intent: UseNextExerciseLastTimedRestTimeIntent(),
            phrases: [
                "Use next exercise last timed rest in \(.applicationName)",
                "Set rest to next exercise last timed rest in \(.applicationName)",
                "Use next lift last timed rest in \(.applicationName)"
            ],
            shortTitle: "Use Next Exercise Last Timed Rest Time",
            systemImageName: "clock.arrow.circlepath"
        )

        AppShortcut(
            intent: NextExerciseLastTimedRestQueryIntent(),
            phrases: [
                "Next exercise last timed rest in \(.applicationName)",
                "What was last timed rest next exercise in \(.applicationName)",
                "Last timed rest next exercise in \(.applicationName)"
            ],
            shortTitle: "Next Exercise Last Timed Rest",
            systemImageName: "timer"
        )

        AppShortcut(
            intent: NextExerciseTimedSetsLoggedQueryIntent(),
            phrases: [
                "Next exercise timed sets logged in \(.applicationName)",
                "How many timed sets next exercise in \(.applicationName)",
                "Timed sets logged next exercise in \(.applicationName)"
            ],
            shortTitle: "Next Exercise Timed Sets Logged",
            systemImageName: "checkmark.circle"
        )
    }
}

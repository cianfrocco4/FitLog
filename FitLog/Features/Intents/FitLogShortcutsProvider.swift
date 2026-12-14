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
            intent: UsePreviousExerciseLastTimedRestTimeIntent(),
            phrases: [
                "Use previous exercise last timed rest in \(.applicationName)",
                "Set rest to previous exercise last timed rest in \(.applicationName)",
                "Use last lift last timed rest in \(.applicationName)"
            ],
            shortTitle: "Use Previous Exercise Last Timed Rest Time",
            systemImageName: "clock.arrow.circlepath"
        )

        AppShortcut(
            intent: PreviousExerciseLastTimedRestQueryIntent(),
            phrases: [
                "Previous exercise last timed rest in \(.applicationName)",
                "What was last timed rest previous exercise in \(.applicationName)",
                "Last timed rest previous exercise in \(.applicationName)"
            ],
            shortTitle: "Previous Exercise Last Timed Rest",
            systemImageName: "timer"
        )

        AppShortcut(
            intent: PreviousExerciseTimedSetsLoggedQueryIntent(),
            phrases: [
                "Previous exercise timed sets logged in \(.applicationName)",
                "How many timed sets previous exercise in \(.applicationName)",
                "Timed sets logged previous exercise in \(.applicationName)"
            ],
            shortTitle: "Previous Exercise Timed Sets Logged",
            systemImageName: "checkmark.circle"
        )
    }
}

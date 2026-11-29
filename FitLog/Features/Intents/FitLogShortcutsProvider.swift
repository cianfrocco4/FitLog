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
            intent: UsePreviousExerciseLastWarmupRestTimeIntent(),
            phrases: [
                "Use previous exercise last warmup rest in \(.applicationName)",
                "Set rest to previous exercise last warmup rest in \(.applicationName)",
                "Use previous lift last warmup rest in \(.applicationName)"
            ],
            shortTitle: "Use Previous Exercise Last Warmup Rest Time",
            systemImageName: "clock.arrow.circlepath"
        )

        AppShortcut(
            intent: PreviousExerciseLastWarmupRestQueryIntent(),
            phrases: [
                "Previous exercise last warmup rest in \(.applicationName)",
                "What was last warmup rest previous exercise in \(.applicationName)",
                "Last warmup rest previous exercise in \(.applicationName)"
            ],
            shortTitle: "Previous Exercise Last Warmup Rest",
            systemImageName: "timer"
        )

        AppShortcut(
            intent: PreviousExerciseWarmupSetsLoggedQueryIntent(),
            phrases: [
                "Previous exercise warmup sets logged in \(.applicationName)",
                "How many warmup sets previous exercise in \(.applicationName)",
                "Warmup sets logged previous exercise in \(.applicationName)"
            ],
            shortTitle: "Previous Exercise Warmup Sets Logged",
            systemImageName: "checkmark.circle"
        )
    }
}

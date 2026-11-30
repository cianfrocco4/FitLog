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
            intent: UseNextExerciseLastWarmupRestTimeIntent(),
            phrases: [
                "Use next exercise last warmup rest in \(.applicationName)",
                "Set rest to next exercise last warmup rest in \(.applicationName)",
                "Use next lift last warmup rest in \(.applicationName)"
            ],
            shortTitle: "Use Next Exercise Last Warmup Rest Time",
            systemImageName: "clock.arrow.circlepath"
        )

        AppShortcut(
            intent: NextExerciseLastWarmupRestQueryIntent(),
            phrases: [
                "Next exercise last warmup rest in \(.applicationName)",
                "What was last warmup rest next exercise in \(.applicationName)",
                "Last warmup rest next exercise in \(.applicationName)"
            ],
            shortTitle: "Next Exercise Last Warmup Rest",
            systemImageName: "timer"
        )

        AppShortcut(
            intent: NextExerciseWarmupSetsLoggedQueryIntent(),
            phrases: [
                "Next exercise warmup sets logged in \(.applicationName)",
                "How many warmup sets next exercise in \(.applicationName)",
                "Warmup sets logged next exercise in \(.applicationName)"
            ],
            shortTitle: "Next Exercise Warmup Sets Logged",
            systemImageName: "checkmark.circle"
        )
    }
}

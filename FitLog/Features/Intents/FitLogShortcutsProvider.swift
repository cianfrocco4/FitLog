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
            intent: UseThisExerciseLastAmrapRestTimeIntent(),
            phrases: [
                "Use this exercise last AMRAP rest in \(.applicationName)",
                "Set rest to this exercise last AMRAP rest in \(.applicationName)",
                "Use this lift last AMRAP rest in \(.applicationName)"
            ],
            shortTitle: "Use This Exercise Last AMRAP Rest Time",
            systemImageName: "clock.arrow.circlepath"
        )

        AppShortcut(
            intent: ThisExerciseLastAmrapRestQueryIntent(),
            phrases: [
                "This exercise last AMRAP rest in \(.applicationName)",
                "What was last AMRAP rest this exercise in \(.applicationName)",
                "Last AMRAP rest this exercise in \(.applicationName)"
            ],
            shortTitle: "This Exercise Last AMRAP Rest",
            systemImageName: "timer"
        )

        AppShortcut(
            intent: ThisExerciseAmrapSetsLoggedQueryIntent(),
            phrases: [
                "This exercise AMRAP sets logged in \(.applicationName)",
                "How many AMRAP sets this exercise in \(.applicationName)",
                "AMRAP sets logged this exercise in \(.applicationName)"
            ],
            shortTitle: "This Exercise AMRAP Sets Logged",
            systemImageName: "checkmark.circle"
        )
    }
}

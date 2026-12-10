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
            intent: UsePreviousExerciseLastAmrapRestTimeIntent(),
            phrases: [
                "Use previous exercise last AMRAP rest in \(.applicationName)",
                "Set rest to previous exercise last AMRAP rest in \(.applicationName)",
                "Use last lift last AMRAP rest in \(.applicationName)"
            ],
            shortTitle: "Use Previous Exercise Last AMRAP Rest Time",
            systemImageName: "clock.arrow.circlepath"
        )

        AppShortcut(
            intent: PreviousExerciseLastAmrapRestQueryIntent(),
            phrases: [
                "Previous exercise last AMRAP rest in \(.applicationName)",
                "What was last AMRAP rest previous exercise in \(.applicationName)",
                "Last AMRAP rest previous exercise in \(.applicationName)"
            ],
            shortTitle: "Previous Exercise Last AMRAP Rest",
            systemImageName: "timer"
        )

        AppShortcut(
            intent: PreviousExerciseAmrapSetsLoggedQueryIntent(),
            phrases: [
                "Previous exercise AMRAP sets logged in \(.applicationName)",
                "How many AMRAP sets previous exercise in \(.applicationName)",
                "AMRAP sets logged previous exercise in \(.applicationName)"
            ],
            shortTitle: "Previous Exercise AMRAP Sets Logged",
            systemImageName: "checkmark.circle"
        )
    }
}

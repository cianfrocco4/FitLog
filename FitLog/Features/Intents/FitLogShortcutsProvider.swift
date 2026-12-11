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
            intent: UseNextExerciseLastAmrapRestTimeIntent(),
            phrases: [
                "Use next exercise last AMRAP rest in \(.applicationName)",
                "Set rest to next exercise last AMRAP rest in \(.applicationName)",
                "Use next lift last AMRAP rest in \(.applicationName)"
            ],
            shortTitle: "Use Next Exercise Last AMRAP Rest Time",
            systemImageName: "clock.arrow.circlepath"
        )

        AppShortcut(
            intent: NextExerciseLastAmrapRestQueryIntent(),
            phrases: [
                "Next exercise last AMRAP rest in \(.applicationName)",
                "What was last AMRAP rest next exercise in \(.applicationName)",
                "Last AMRAP rest next exercise in \(.applicationName)"
            ],
            shortTitle: "Next Exercise Last AMRAP Rest",
            systemImageName: "timer"
        )

        AppShortcut(
            intent: NextExerciseAmrapSetsLoggedQueryIntent(),
            phrases: [
                "Next exercise AMRAP sets logged in \(.applicationName)",
                "How many AMRAP sets next exercise in \(.applicationName)",
                "AMRAP sets logged next exercise in \(.applicationName)"
            ],
            shortTitle: "Next Exercise AMRAP Sets Logged",
            systemImageName: "checkmark.circle"
        )
    }
}

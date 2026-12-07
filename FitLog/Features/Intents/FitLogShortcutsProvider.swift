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
            intent: UseNextExerciseLastFailureRestTimeIntent(),
            phrases: [
                "Use next exercise last failure rest in \(.applicationName)",
                "Set rest to next exercise last failure rest in \(.applicationName)",
                "Use next lift last failure rest in \(.applicationName)"
            ],
            shortTitle: "Use Next Exercise Last Failure Rest Time",
            systemImageName: "clock.arrow.circlepath"
        )

        AppShortcut(
            intent: NextExerciseLastFailureRestQueryIntent(),
            phrases: [
                "Next exercise last failure rest in \(.applicationName)",
                "What was last failure rest next exercise in \(.applicationName)",
                "Last failure rest next exercise in \(.applicationName)"
            ],
            shortTitle: "Next Exercise Last Failure Rest",
            systemImageName: "timer"
        )

        AppShortcut(
            intent: NextExerciseFailureSetsLoggedQueryIntent(),
            phrases: [
                "Next exercise failure sets logged in \(.applicationName)",
                "How many failure sets next exercise in \(.applicationName)",
                "Failure sets logged next exercise in \(.applicationName)"
            ],
            shortTitle: "Next Exercise Failure Sets Logged",
            systemImageName: "checkmark.circle"
        )
    }
}

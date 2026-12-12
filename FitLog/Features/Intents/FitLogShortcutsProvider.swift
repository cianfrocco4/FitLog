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
            intent: UseThisWorkoutLastAmrapRestTimeIntent(),
            phrases: [
                "Use this workout last AMRAP rest in \(.applicationName)",
                "Set rest to this workout last AMRAP rest in \(.applicationName)",
                "Use last AMRAP rest this workout in \(.applicationName)"
            ],
            shortTitle: "Use This Workout Last AMRAP Rest Time",
            systemImageName: "clock.arrow.circlepath"
        )

        AppShortcut(
            intent: ThisWorkoutLastAmrapRestQueryIntent(),
            phrases: [
                "This workout last AMRAP rest in \(.applicationName)",
                "What was last AMRAP rest this workout in \(.applicationName)",
                "Last AMRAP rest this workout in \(.applicationName)"
            ],
            shortTitle: "This Workout Last AMRAP Rest",
            systemImageName: "timer"
        )

        AppShortcut(
            intent: ThisWorkoutAmrapSetsLoggedQueryIntent(),
            phrases: [
                "This workout AMRAP sets logged in \(.applicationName)",
                "How many AMRAP sets this workout in \(.applicationName)",
                "AMRAP sets logged this workout in \(.applicationName)"
            ],
            shortTitle: "This Workout AMRAP Sets Logged",
            systemImageName: "checkmark.circle"
        )
    }
}

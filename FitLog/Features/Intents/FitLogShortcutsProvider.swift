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
            intent: UseThisWorkoutLastTimedRestTimeIntent(),
            phrases: [
                "Use this workout last timed rest in \(.applicationName)",
                "Set rest to this workout last timed rest in \(.applicationName)",
                "Use last timed rest this workout in \(.applicationName)"
            ],
            shortTitle: "Use This Workout Last Timed Rest Time",
            systemImageName: "clock.arrow.circlepath"
        )

        AppShortcut(
            intent: ThisWorkoutLastTimedRestQueryIntent(),
            phrases: [
                "This workout last timed rest in \(.applicationName)",
                "What was last timed rest this workout in \(.applicationName)",
                "Last timed rest this workout in \(.applicationName)"
            ],
            shortTitle: "This Workout Last Timed Rest",
            systemImageName: "timer"
        )

        AppShortcut(
            intent: ThisWorkoutTimedSetsLoggedQueryIntent(),
            phrases: [
                "This workout timed sets logged in \(.applicationName)",
                "How many timed sets this workout in \(.applicationName)",
                "Timed sets logged this workout in \(.applicationName)"
            ],
            shortTitle: "This Workout Timed Sets Logged",
            systemImageName: "checkmark.circle"
        )
    }
}

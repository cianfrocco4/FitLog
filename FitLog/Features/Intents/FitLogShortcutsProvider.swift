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
            intent: UseThisWorkoutLastDropSetRestTimeIntent(),
            phrases: [
                "Use this workout last drop set rest in \(.applicationName)",
                "Set rest to this workout last drop set rest in \(.applicationName)",
                "Use last drop set rest in \(.applicationName)"
            ],
            shortTitle: "Use This Workout Last Drop Set Rest Time",
            systemImageName: "clock.arrow.circlepath"
        )

        AppShortcut(
            intent: ThisWorkoutLastDropSetRestQueryIntent(),
            phrases: [
                "This workout last drop set rest in \(.applicationName)",
                "What was last drop set rest this workout in \(.applicationName)",
                "Last drop set rest this workout in \(.applicationName)"
            ],
            shortTitle: "This Workout Last Drop Set Rest",
            systemImageName: "timer"
        )

        AppShortcut(
            intent: ThisWorkoutDropSetsLoggedQueryIntent(),
            phrases: [
                "This workout drop sets logged in \(.applicationName)",
                "How many drop sets this workout in \(.applicationName)",
                "Drop sets logged this workout in \(.applicationName)"
            ],
            shortTitle: "This Workout Drop Sets Logged",
            systemImageName: "checkmark.circle"
        )
    }
}

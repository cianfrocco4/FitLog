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
            intent: UseThisWorkoutLastFailureRestTimeIntent(),
            phrases: [
                "Use this workout last failure rest in \(.applicationName)",
                "Set rest to this workout last failure rest in \(.applicationName)",
                "Use last failure rest this workout in \(.applicationName)"
            ],
            shortTitle: "Use This Workout Last Failure Rest Time",
            systemImageName: "clock.arrow.circlepath"
        )

        AppShortcut(
            intent: ThisWorkoutLastFailureRestQueryIntent(),
            phrases: [
                "This workout last failure rest in \(.applicationName)",
                "What was last failure rest this workout in \(.applicationName)",
                "Last failure rest this workout in \(.applicationName)"
            ],
            shortTitle: "This Workout Last Failure Rest",
            systemImageName: "timer"
        )

        AppShortcut(
            intent: ThisWorkoutFailureSetsLoggedQueryIntent(),
            phrases: [
                "This workout failure sets logged in \(.applicationName)",
                "How many failure sets this workout in \(.applicationName)",
                "Failure sets logged this workout in \(.applicationName)"
            ],
            shortTitle: "This Workout Failure Sets Logged",
            systemImageName: "checkmark.circle"
        )
    }
}

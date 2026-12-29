//
//  HomeAddMenuPresentation.swift
//  FitLog
//
//  Home's top-right + menu is creation-only. View and tab shortcuts stay
//  on their own screens, tabs, or existing hero controls.
//

import Foundation

enum HomeAddMenuPresentation {
    static let newWorkoutTitle = "New workout"
    static var buildProgramTitle: String { ProgramBuilderCopy.homeAddMenuTitle }
    static let newExerciseTitle = "New exercise"

    static let creationActionTitles = [
        newWorkoutTitle,
        buildProgramTitle,
        newExerciseTitle
    ]

    static let excludedViewShortcutTitles = [
        "Progress",
        "Readiness",
        "Ask Coach"
    ]

    static let accessibilityHint = "New workout, program, or exercise"

    static func containsOnlyCreationActions(_ titles: [String]) -> Bool {
        titles == creationActionTitles
    }

    static func excludesViewShortcuts(_ titles: [String]) -> Bool {
        excludedViewShortcutTitles.allSatisfy { !titles.contains($0) }
    }
}

//
//  ActiveWorkoutExerciseMenuPresentation.swift
//  FitLog
//
//  Focused-exercise overflow: Swap, Skip, Repeat last, Warm-up, Superset,
//  Rest, and completion live in one menu beside the exercise title.
//

import Foundation

enum ActiveWorkoutExerciseMenuAction: String, Equatable, Sendable, CaseIterable {
    case swap
    case skip
    case repeatLast
    case warmup
    case superset
    case rest
    case completion
    case bodyweight
    case plates
    case notes
    case fullLog

    var title: String {
        switch self {
        case .swap: return "Swap"
        case .skip: return "Skip"
        case .repeatLast: return "Repeat last"
        case .warmup: return "Warm-up"
        case .superset: return "Superset"
        case .rest: return "Rest"
        case .completion: return "Done"
        case .bodyweight: return "Bodyweight"
        case .plates: return "Plates"
        case .notes: return "Notes"
        case .fullLog: return "Full log"
        }
    }
}

struct ActiveWorkoutExerciseMenuPresentation: Equatable, Sendable {
    let exerciseName: String
    let actions: [ActiveWorkoutExerciseMenuAction]
    let completionTitle: String
    let overflowAccessibilityLabel: String
    let hitTarget: Double

    static let requiredActions: [ActiveWorkoutExerciseMenuAction] = [
        .swap,
        .skip,
        .repeatLast,
        .warmup,
        .superset,
        .rest,
        .completion,
        .bodyweight,
        .plates,
        .notes,
        .fullLog
    ]

    static func make(
        exerciseName: String,
        isCompleted: Bool
    ) -> ActiveWorkoutExerciseMenuPresentation {
        ActiveWorkoutExerciseMenuPresentation(
            exerciseName: exerciseName,
            actions: requiredActions,
            completionTitle: isCompleted ? "Undo done" : "Done",
            overflowAccessibilityLabel: "More actions for \(exerciseName)",
            hitTarget: 44
        )
    }

    func title(for action: ActiveWorkoutExerciseMenuAction) -> String {
        if action == .completion {
            return completionTitle
        }
        return action.title
    }
}

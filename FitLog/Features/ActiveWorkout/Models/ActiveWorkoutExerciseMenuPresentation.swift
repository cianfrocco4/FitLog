//
//  ActiveWorkoutExerciseMenuPresentation.swift
//  FitLog
//
//  Focused-exercise overflow stays at seven concise items. Deeper setup
//  lives in the Exercise options half-sheet.
//

import Foundation

enum ActiveWorkoutExerciseMenuAction: String, Equatable, Sendable, CaseIterable {
    case swap
    case skip
    case repeatLast
    case warmup
    case superset
    case rest
    case exerciseOptions

    var title: String {
        switch self {
        case .swap: return "Swap"
        case .skip: return "Skip"
        case .repeatLast: return "Repeat last"
        case .warmup: return "Warm-up"
        case .superset: return "Superset"
        case .rest: return "Rest"
        case .exerciseOptions: return "Exercise options"
        }
    }
}

struct ActiveWorkoutExerciseMenuPresentation: Equatable, Sendable {
    let exerciseName: String
    let actions: [ActiveWorkoutExerciseMenuAction]
    let overflowAccessibilityLabel: String
    let hitTarget: Double
    let maximumTopLevelItems: Int

    static let maximumTopLevelItems = 7

    static let requiredActions: [ActiveWorkoutExerciseMenuAction] = [
        .swap,
        .skip,
        .repeatLast,
        .warmup,
        .superset,
        .rest,
        .exerciseOptions
    ]

    static func make(
        exerciseName: String,
        isCompleted: Bool
    ) -> ActiveWorkoutExerciseMenuPresentation {
        _ = isCompleted
        return ActiveWorkoutExerciseMenuPresentation(
            exerciseName: exerciseName,
            actions: requiredActions,
            overflowAccessibilityLabel: "More actions for \(exerciseName)",
            hitTarget: 44,
            maximumTopLevelItems: maximumTopLevelItems
        )
    }

    func title(for action: ActiveWorkoutExerciseMenuAction) -> String {
        action.title
    }

    var hasDuplicateSupersetEntries: Bool {
        let titles = actions.map(\.title)
        let supersetTitles = titles.filter {
            $0.localizedCaseInsensitiveContains("superset")
        }
        return supersetTitles.count > 1
    }
}

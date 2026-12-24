//
//  WorkoutSetTypeCycle.swift
//  FitLog
//
//  Fast 1-tap cycle: Working → Warm-up (W) → Drop-Set (D) → Failure (F)
//  → AMRAP → Timed, wrapping back to Working.
//

import Foundation

enum WorkoutSetTypeCycle {
    /// Strength logger cycle. Cardio interval types stay off this list.
    static let orderedTypes: [ExerciseSetType] = [
        .working, .warmup, .dropSet, .failure, .amrap, .timed
    ]

    static func cycleTypes(dropSetEnabled: Bool) -> [ExerciseSetType] {
        dropSetEnabled ? orderedTypes : orderedTypes.filter { $0 != .dropSet }
    }

    static func next(
        after current: ExerciseSetType,
        dropSetEnabled: Bool
    ) -> ExerciseSetType {
        let types = cycleTypes(dropSetEnabled: dropSetEnabled)
        guard let index = types.firstIndex(of: current) else {
            return types.first ?? .working
        }
        return types[(index + 1) % types.count]
    }

    /// Always-visible badge copy for the inline set row, including Working.
    static func rowBadge(for type: ExerciseSetType) -> String {
        compactBadge(for: type) ?? "Work"
    }

    static func compactBadge(for type: ExerciseSetType) -> String? {
        switch type {
        case .working: return nil
        case .warmup: return "W"
        case .dropSet: return "D"
        case .failure: return "F"
        case .amrap: return "A"
        case .timed: return "T"
        case .intervalWork: return "I"
        case .intervalRest: return "R"
        case .steadyState: return "S"
        }
    }

    static func cycleLabel(for type: ExerciseSetType) -> String {
        switch type {
        case .working: return "Working"
        case .warmup: return "Warm-up (W)"
        case .dropSet: return "Drop-Set (D)"
        case .failure: return "Failure (F)"
        case .amrap: return "AMRAP"
        case .timed: return "Timed"
        case .intervalWork: return "Interval"
        case .intervalRest: return "Rest"
        case .steadyState: return "Steady"
        }
    }
}

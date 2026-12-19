//
//  WorkoutSetTypeCycle.swift
//  FitLog
//
//  Fast 1-tap cycle: Working → Warm-up (W) → Drop-Set (D) → Failure (F).
//

import Foundation

enum WorkoutSetTypeCycle {
    static let orderedTypes: [ExerciseSetType] = [.working, .warmup, .dropSet, .failure]

    static func next(
        after current: ExerciseSetType,
        dropSetEnabled: Bool
    ) -> ExerciseSetType {
        let types = dropSetEnabled ? orderedTypes : orderedTypes.filter { $0 != .dropSet }
        guard let index = types.firstIndex(of: current) else {
            return types.first ?? .working
        }
        return types[(index + 1) % types.count]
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

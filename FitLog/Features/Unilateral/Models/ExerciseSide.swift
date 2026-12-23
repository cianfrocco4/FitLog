//
//  ExerciseSide.swift
//  FitLog
//
//  Typed left / right values for unilateral logging. Issue #163 (side-aware
//  training limitations) can reuse these types without a schema migration.
//

import Foundation

/// Which side of a unilateral (single-arm / single-leg) movement a value belongs to.
enum ExerciseSide: String, Codable, CaseIterable, Sendable, Identifiable, Hashable {
    case left
    case right

    var id: String { rawValue }

    /// Compact logger / Prev-column label.
    var shortLabel: String {
        switch self {
        case .left: return "L"
        case .right: return "R"
        }
    }

    var displayName: String {
        switch self {
        case .left: return "Left"
        case .right: return "Right"
        }
    }
}

/// Per-set left and right load. Stored in the V6 exercise-log JSON sidecar and
/// on `LoggedSet` for JSON backup / active-session round-trips.
struct UnilateralSetEntry: Codable, Equatable, Hashable, Sendable {
    var leftWeight: Double
    var leftReps: Int
    var rightWeight: Double
    var rightReps: Int

    init(
        leftWeight: Double,
        leftReps: Int,
        rightWeight: Double,
        rightReps: Int
    ) {
        self.leftWeight = leftWeight
        self.leftReps = leftReps
        self.rightWeight = rightWeight
        self.rightReps = rightReps
    }

    func weight(for side: ExerciseSide) -> Double {
        switch side {
        case .left: return leftWeight
        case .right: return rightWeight
        }
    }

    func reps(for side: ExerciseSide) -> Int {
        switch side {
        case .left: return leftReps
        case .right: return rightReps
        }
    }

    /// Combined tonnage for both sides. Used when a logged set carries L/R values.
    var totalVolumeLoad: Double {
        leftWeight * Double(max(0, leftReps)) + rightWeight * Double(max(0, rightReps))
    }

    /// Heavier side, then higher reps, so existing bilateral charts and the PR
    /// table still see a representative load without mixing left and right records.
    var representativeWeight: Double {
        if leftReps <= 0 { return rightWeight }
        if rightReps <= 0 { return leftWeight }
        if leftWeight > rightWeight + 0.0001 { return leftWeight }
        if rightWeight > leftWeight + 0.0001 { return rightWeight }
        return max(leftWeight, rightWeight)
    }

    var representativeReps: Int {
        if leftReps <= 0 { return rightReps }
        if rightReps <= 0 { return leftReps }
        if leftWeight > rightWeight + 0.0001 { return leftReps }
        if rightWeight > leftWeight + 0.0001 { return rightReps }
        return max(leftReps, rightReps)
    }

    var hasAnyWork: Bool {
        leftReps > 0 || rightReps > 0
    }

    /// Builds an entry from a bilateral set so toggling unilateral mid-session
    /// can seed both sides from the last logged load.
    static func mirroring(_ set: LoggedSet) -> UnilateralSetEntry {
        if let existing = set.unilateral { return existing }
        return UnilateralSetEntry(
            leftWeight: set.weight,
            leftReps: set.reps,
            rightWeight: set.weight,
            rightReps: set.reps
        )
    }
}

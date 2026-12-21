//
//  MissedDayRescheduleModels.swift
//  FitLog
//
//  Pure missed-day detection, before → after diffs, and reversible override patches.
//

import Foundation

enum MissedDayScheduleItem: Equatable, Sendable {
    case rest
    case unscheduled
    case workout(planRef: WorkoutPlanRef, name: String)

    var displayName: String {
        switch self {
        case .rest:
            return "Rest"
        case .unscheduled:
            return "Unscheduled"
        case .workout(_, let name):
            return name
        }
    }

    var planRef: WorkoutPlanRef? {
        if case .workout(let ref, _) = self { return ref }
        return nil
    }
}

struct MissedTrainingDay: Equatable, Sendable, Identifiable {
    var dayKey: String
    var date: Date
    var planRef: WorkoutPlanRef
    var workoutName: String

    var id: String { dayKey }
}

enum MissedDayRescheduleKind: String, Equatable, Sendable {
    case shiftToOpenDay
    case swapWithFresherDay
    case pushForward
    case noOp
}

struct MissedDayRescheduleDayDiff: Equatable, Sendable, Identifiable {
    var dayKey: String
    var date: Date
    var before: MissedDayScheduleItem
    var after: MissedDayScheduleItem
    var summary: String
    var recoveryWarningIntroduced: Bool
    var recoveryWarningResolved: Bool

    var id: String { dayKey }
}

/// Prior `dayOverrides` entries for every date the proposal touches.
/// A missing key means that date had no override before apply.
struct MissedDayRescheduleUndoToken: Equatable, Sendable {
    var priorOverridesByDayKey: [String: ScheduleDayOverride]
    var touchedDayKeys: [String]
}

struct MissedDayRescheduleProposal: Equatable, Sendable, Identifiable {
    var id: String
    var kind: MissedDayRescheduleKind
    var missedDays: [MissedTrainingDay]
    var diffs: [MissedDayRescheduleDayDiff]
    var summary: String
    /// Resulting override for each touched day. `nil` removes the override.
    var overridePatch: [String: ScheduleDayOverride?]
}

struct MissedDayRescheduleApplyResult: Equatable, Sendable {
    var dayOverrides: [String: ScheduleDayOverride]
    var undoToken: MissedDayRescheduleUndoToken
}

//
//  WeeklyRecapModels.swift
//  FitLog
//
//  Primitive weekly recap snapshot. Generation stays on-device and unit-testable.
//

import Foundation

struct WeeklyRecapMuscleShare: Equatable, Sendable, Identifiable {
    var name: String
    var volumeLbRep: Double

    var id: String { name }
}

struct WeeklyRecap: Equatable, Sendable {
    var weekKey: String
    var weekStart: Date
    var weekEndExclusive: Date
    var sessionsCompleted: Int
    /// Nil when Plan history is missing or incomplete. Never invent a schedule.
    var sessionsPlanned: Int?
    var volumeLbRep: Double
    var volumePriorWeekLbRep: Double
    var volumeDeltaFraction: Double?
    var prCount: Int
    var prHighlight: String?
    var topMuscles: [WeeklyRecapMuscleShare]
    var dayStreak: Int
    var consistencyLockActive: Bool
    var consistencyLockReasonTitle: String?
    var isEmptyWeek: Bool
    var headline: String
    var sessionsLine: String
    var volumeLine: String
    var prLine: String
    var musclesLine: String
    var streakLine: String
    var consistencyLine: String?

    var citesPlannedSessions: Bool { HistoryWeeklySessionsLine.citesPlannedCount(sessionsPlanned) }

    var accessibilitySummary: String {
        var parts = [headline, sessionsLine, volumeLine, prLine, musclesLine, streakLine]
        if let consistencyLine {
            parts.append(consistencyLine)
        }
        return parts.joined(separator: " ")
    }
}

struct WeeklyRecapInput: Sendable {
    var now: Date
    var calendar: Calendar
    var weekContaining: Date
    var completedSessions: [WorkoutSession]
    var historySessions: [WorkoutSession]
    var plannedSessions: Int?
    var plannedHistoryComplete: Bool
    var musclesByExerciseID: [UUID: [String]]
    var dayStreak: Int
    var consistencyLockWindows: [ConsistencyLockWindow]
    var weightUnit: WeightDisplayUnit
}

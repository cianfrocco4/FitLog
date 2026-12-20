//
//  OnDeviceAIModels.swift
//  FitLog
//
//  Domain models for on-device / routed AI proposals (app-wide, no FoundationModels import).
//

import Foundation

enum OnDeviceAIAvailability: Equatable, Sendable {
    case available
    case unavailable(reason: String)

    var isAvailable: Bool {
        if case .available = self { return true }
        return false
    }

    var userFacingMessage: String {
        switch self {
        case .available:
            return "On-device Apple Intelligence is available."
        case .unavailable(let reason):
            return reason
        }
    }
}

enum AIRouteUsed: String, Codable, Sendable {
    case onDevice
    case cloud
    case heuristic
}

/// Action kinds the Daily Adjust flow can apply to today's plan.
enum DailyAdjustActionKind: String, Codable, Sendable, CaseIterable {
    case makeLighter
    case markRest
    case keepAsPlanned
    case swapFocusNote
}

struct DailyAdjustmentChange: Equatable, Codable, Sendable, Identifiable {
    var id: String { "\(kind.rawValue)-\(detail)" }
    var kind: DailyAdjustActionKind
    var detail: String
}

struct DailyAdjustmentProposal: Equatable, Codable, Sendable {
    var summary: String
    var changes: [DailyAdjustmentChange]
    var rationale: String
    /// Always true in generated output; UI shows medical disclaimer separately.
    var disclaimerAck: Bool
    var routeUsed: AIRouteUsed
}

struct WeeklyInsight: Equatable, Codable, Sendable {
    var weekKey: String
    var title: String
    var narrative: String
    var highlights: [String]
    var risks: [String]
    var nextActions: [String]
    var routeUsed: AIRouteUsed
    var generatedAt: Date
}

struct ExerciseSubstitutionCandidate: Equatable, Codable, Sendable, Identifiable {
    var id: UUID
    var exerciseName: String
    var rationale: String
}

struct FormCueResult: Equatable, Codable, Sendable {
    var cues: [String]
    var routeUsed: AIRouteUsed
}

struct FlaggedPlannedExercise: Codable, Equatable, Sendable {
    var name: String
    var mode: LimitationMode
    var regions: [LimitationBodyRegion]
    var exerciseId: UUID? = nil
    /// Which matching planned row this is when the same exercise appears more than once.
    var occurrenceIndex: Int = 0
}

struct DailyAdjustContextPack: Equatable, Sendable {
    var dayKey: String
    var readinessScore: Int?
    var readinessSummary: String
    var plannedWorkoutName: String
    var plannedWorkoutDetail: String
    var recentLoadSummary: String
    var userNote: String
    var hasDynamicProgram: Bool
    /// Component rows on the score. `0` with a score of `0` is the placeholder, not a real zero.
    var readinessComponentCount: Int = 0
    var busyDayPolicy: BusyDayPolicy? = nil
    /// Completed sessions that ended today. Feeds tomorrow's readiness, not today's score.
    var trainedTodaySessionCount: Int = 0
    var trainedTodayHardSets: Int = 0
    var activeLimitationsSummary: String = ""
    var flaggedPlannedExercises: [FlaggedPlannedExercise] = []

    var trainedTodaySummary: String {
        guard trainedTodaySessionCount > 0 else { return "none yet" }
        return "\(trainedTodaySessionCount) workout\(trainedTodaySessionCount == 1 ? "" : "s") completed, \(trainedTodayHardSets) hard sets (counts toward tomorrow's readiness, not today's score)"
    }
}

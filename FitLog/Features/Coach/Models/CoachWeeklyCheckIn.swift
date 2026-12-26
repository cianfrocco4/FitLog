//
//  CoachWeeklyCheckIn.swift
//  FitLog
//
//  Primitive weekly Coach check-in snapshot, summary, and proposal models.
//  No store types — generation stays on-device and unit-testable.
//

import Foundation

enum CoachWeeklyCheckInProposalKind: String, Equatable, Sendable, CaseIterable {
    case progressionNudge
    case readinessDeload
    case adherenceDeload
    case limitationSwap
    case limitationVolume
}

struct CoachWeeklyCheckInReadinessPoint: Equatable, Sendable {
    var dayKey: String
    var score: Int
}

struct CoachWeeklyCheckInProgressionCandidate: Equatable, Sendable {
    var exerciseId: UUID
    var exerciseName: String
    var currentWeightLb: Double?
    var currentSets: Int
    var currentReps: String
    var proposedReps: Int
    var dayKey: String?
    var dayIndex: Int?
}

struct CoachWeeklyCheckInScheduledExercise: Equatable, Sendable {
    var exerciseId: UUID
    var exerciseName: String
    var sets: Int
    var reps: String
    var dayIndex: Int
    var dayKey: String
    var dayName: String
}

struct CoachWeeklyCheckInLimitationOverlap: Equatable, Sendable {
    var scheduled: CoachWeeklyCheckInScheduledExercise
    var mode: LimitationMode
    var regionTitle: String
    var swapToExerciseId: UUID?
    var swapToExerciseName: String?
}

struct CoachWeeklyCheckInInput: Equatable, Sendable {
    var now: Date
    var calendar: Calendar
    var weekKey: String
    var reviewedWeekKey: String
    var completedSessionsLastWeek: Int
    var plannedSessionsLastWeek: Int
    /// False when last week's Plan history is missing freezes or overrides.
    var plannedSessionsLastWeekIsComplete: Bool
    var completedSessionsPriorWeek: Int
    var lifetimeCompletedSessions: Int
    var prCountLastWeek: Int
    var prHighlight: String?
    var volumeLastWeekLbRep: Double
    var volumePriorWeekLbRep: Double
    var readinessLastWeek: [CoachWeeklyCheckInReadinessPoint]
    var readinessPriorWeekAverage: Double?
    var limitationSummary: String?
    var limitationOverlap: CoachWeeklyCheckInLimitationOverlap?
    var consistencyLockActive: Bool
    var consistencyLockReasonTitle: String?
    var hasScheduledPlan: Bool
    var hasRecentTrainingActivity: Bool
    var progressionCandidate: CoachWeeklyCheckInProgressionCandidate?
    var nextTrainingDayIndex: Int?
    var nextTrainingDayKey: String?
    var nextTrainingDayName: String?
    var nextTrainingFocus: String?
    var weightUnit: WeightDisplayUnit
    var hasActiveProgram: Bool
    var hasActiveSession: Bool

    static func empty(
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> CoachWeeklyCheckInInput {
        CoachWeeklyCheckInInput(
            now: now,
            calendar: calendar,
            weekKey: TrainingProgramState.isoWeekKey(for: now, calendar: calendar),
            reviewedWeekKey: "",
            completedSessionsLastWeek: 0,
            plannedSessionsLastWeek: 0,
            plannedSessionsLastWeekIsComplete: false,
            completedSessionsPriorWeek: 0,
            lifetimeCompletedSessions: 0,
            prCountLastWeek: 0,
            prHighlight: nil,
            volumeLastWeekLbRep: 0,
            volumePriorWeekLbRep: 0,
            readinessLastWeek: [],
            readinessPriorWeekAverage: nil,
            limitationSummary: nil,
            limitationOverlap: nil,
            consistencyLockActive: false,
            consistencyLockReasonTitle: nil,
            hasScheduledPlan: false,
            hasRecentTrainingActivity: false,
            progressionCandidate: nil,
            nextTrainingDayIndex: nil,
            nextTrainingDayKey: nil,
            nextTrainingDayName: nil,
            nextTrainingFocus: nil,
            weightUnit: .pounds,
            hasActiveProgram: false,
            hasActiveSession: false
        )
    }
}

struct CoachWeeklyCheckInSummary: Equatable, Sendable {
    var weekKey: String
    var reviewedWeekKey: String
    var headline: String
    var adherenceLine: String
    var prLine: String
    var volumeLine: String
    var readinessLine: String?
    var limitationLine: String?
    var consistencyLockLine: String?
    var pauseAware: Bool
    /// Inclusive local dates for `reviewedWeekKey`, e.g. `Dec 14–20`.
    var weekRangeLine: String = ""

    var accessibilitySummary: String {
        [
            headline,
            weekRangeLine.isEmpty ? nil : weekRangeLine,
            adherenceLine,
            prLine,
            volumeLine,
            readinessLine,
            limitationLine,
            consistencyLockLine
        ]
        .compactMap { $0 }
        .joined(separator: ". ")
    }
}

struct CoachWeeklyCheckInProposal: Equatable, Identifiable, Sendable {
    var id: UUID
    var kind: CoachWeeklyCheckInProposalKind
    var card: ValidatedCoachActionCard
    var whyPrompt: String
    /// Current-week `yyyy-MM-dd` the mutation should land on. Nil for day-wide deloads that already carry a day key.
    var targetDayKey: String?
}

struct CoachWeeklyCheckIn: Equatable, Sendable {
    var summary: CoachWeeklyCheckInSummary
    var proposals: [CoachWeeklyCheckInProposal]
}

enum CoachWeeklyCheckInRecordStatus: String, Codable, Equatable, Sendable {
    case dismissed
    case applied
}

struct CoachWeeklyCheckInRecord: Codable, Equatable, Sendable {
    var weekKey: String
    var status: CoachWeeklyCheckInRecordStatus
}

/// Live or cycle-resolved plan day supplied by the Coach tab. Keeps the snapshot builder free of store types.
struct CoachWeeklyCheckInPlanDay: Equatable, Sendable {
    var date: Date
    var dayKey: String
    var libraryWorkoutId: UUID?
    /// True when Plan recorded this day via freeze, override, or a live today/future resolution.
    var hasRecordedAssignment: Bool = true
}

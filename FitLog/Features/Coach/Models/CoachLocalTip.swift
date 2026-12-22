//
//  CoachLocalTip.swift
//  FitLog
//
//  Deterministic on-device coaching tip shown to free users on the Coach tab.
//

import Foundation

enum CoachLocalTipKind: String, Equatable, Sendable, CaseIterable {
    case newUser
    case lowReadiness
    case returnAfterGap
    case consecutiveDays
    case balance
    case progression
    case consistency
    case limitationSwap
}

struct CoachLocalTip: Equatable, Sendable {
    var kind: CoachLocalTipKind
    var title: String
    var message: String
    var systemImage: String

    static let guidanceCaption = "General fitness guidance"
}

struct CoachTipReadiness: Equatable, Sendable {
    var score: Int
    var band: ReadinessBand
}

struct CoachTipProgression: Equatable, Sendable {
    var exerciseName: String
    /// Stored pounds. The engine converts this for `CoachLocalTipInput.weightUnit`.
    var suggestedWeightPounds: Double
    var targetReps: String
}

struct CoachLocalTipInput: Equatable, Sendable {
    var now: Date
    var calendar: Calendar
    var completedSessionCount: Int
    /// Start-of-day dates the user finished a session.
    var trainedDays: Set<Date>
    var lastSessionDate: Date?
    /// Distinct trained days in `[today - 6, today]`.
    var sessionsLast7Days: Int
    var readiness: CoachTipReadiness?
    /// Hard sets in the last 14 calendar days, keyed by exercise bucket.
    var bucketHardSets14d: [String: Int]
    var progressionCandidate: CoachTipProgression?
    var weightUnit: WeightDisplayUnit
    var hasSavedWorkoutsOrProgram: Bool
    var flaggedAvoidExerciseName: String? = nil
    var flaggedAvoidRegionTitle: String? = nil
    var pauseWindows: [ConsistencyLockWindow] = []

    init(
        now: Date,
        calendar: Calendar = .current,
        completedSessionCount: Int,
        trainedDays: Set<Date>,
        lastSessionDate: Date?,
        sessionsLast7Days: Int,
        readiness: CoachTipReadiness?,
        bucketHardSets14d: [String: Int],
        progressionCandidate: CoachTipProgression?,
        weightUnit: WeightDisplayUnit,
        hasSavedWorkoutsOrProgram: Bool,
        flaggedAvoidExerciseName: String? = nil,
        flaggedAvoidRegionTitle: String? = nil,
        pauseWindows: [ConsistencyLockWindow] = []
    ) {
        self.now = now
        self.calendar = calendar
        self.completedSessionCount = completedSessionCount
        self.trainedDays = trainedDays
        self.lastSessionDate = lastSessionDate
        self.sessionsLast7Days = sessionsLast7Days
        self.readiness = readiness
        self.bucketHardSets14d = bucketHardSets14d
        self.progressionCandidate = progressionCandidate
        self.weightUnit = weightUnit
        self.hasSavedWorkoutsOrProgram = hasSavedWorkoutsOrProgram
        self.flaggedAvoidExerciseName = flaggedAvoidExerciseName
        self.flaggedAvoidRegionTitle = flaggedAvoidRegionTitle
        self.pauseWindows = pauseWindows
    }
}

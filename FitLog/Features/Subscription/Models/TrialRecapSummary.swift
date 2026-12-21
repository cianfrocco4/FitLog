//
//  TrialRecapSummary.swift
//  FitLog
//
//  Pure trial-period progress for the in-app Day-12 recap card.
//  Callers supply value-type snapshots; this file does not touch persistence.
//

import Foundation

struct TrialRecapSetSnapshot: Equatable, Sendable {
    var countsTowardVolume: Bool
    var volumeLoad: Double
}

struct TrialRecapLiftSnapshot: Equatable, Sendable {
    var exerciseName: String
    var weightLb: Double
    var reps: Int
}

struct TrialRecapWorkoutSnapshot: Equatable, Sendable {
    var completedAt: Date
    var sets: [TrialRecapSetSnapshot]
    var topLifts: [TrialRecapLiftSnapshot]
}

struct TrialRecapPRSnapshot: Equatable, Sendable {
    var exerciseName: String
    var kind: String
    var value: Double
    var achievedAt: Date
}

struct TrialRecapTopLift: Equatable, Sendable, Identifiable {
    var id: String { exerciseName }
    var exerciseName: String
    var weightLb: Double
    var reps: Int
}

struct TrialRecapSummary: Equatable, Sendable {
    var workoutsLogged: Int
    var setsLogged: Int
    var totalVolumeLbRep: Double
    var personalRecordCount: Int
    var topLifts: [TrialRecapTopLift]
    var trialStartedAt: Date
    var trialExpiresAt: Date

    var hasTrainingProgress: Bool {
        workoutsLogged > 0 || setsLogged > 0 || personalRecordCount > 0
    }

    static let empty = TrialRecapSummary(
        workoutsLogged: 0,
        setsLogged: 0,
        totalVolumeLbRep: 0,
        personalRecordCount: 0,
        topLifts: [],
        trialStartedAt: .distantPast,
        trialExpiresAt: .distantPast
    )

    /// Aggregates completed work inside `[trialStartedAt, trialExpiresAt]`.
    static func build(
        workouts: [TrialRecapWorkoutSnapshot],
        personalRecords: [TrialRecapPRSnapshot],
        trialStartedAt: Date,
        trialExpiresAt: Date,
        topLiftLimit: Int = 3
    ) -> TrialRecapSummary {
        let windowStart = min(trialStartedAt, trialExpiresAt)
        let windowEnd = max(trialStartedAt, trialExpiresAt)
        let inWindow = workouts.filter { $0.completedAt >= windowStart && $0.completedAt <= windowEnd }
        let prs = personalRecords.filter { $0.achievedAt >= windowStart && $0.achievedAt <= windowEnd }

        var setsLogged = 0
        var volume = 0.0
        var bestByExercise: [String: TrialRecapTopLift] = [:]

        for workout in inWindow {
            for set in workout.sets where set.countsTowardVolume {
                setsLogged += 1
                volume += max(0, set.volumeLoad)
            }
            for lift in workout.topLifts {
                let name = lift.exerciseName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty, lift.weightLb > 0, lift.reps > 0 else { continue }
                let candidate = TrialRecapTopLift(
                    exerciseName: name,
                    weightLb: lift.weightLb,
                    reps: lift.reps
                )
                if let existing = bestByExercise[name] {
                    if candidate.weightLb > existing.weightLb
                        || (candidate.weightLb == existing.weightLb && candidate.reps > existing.reps) {
                        bestByExercise[name] = candidate
                    }
                } else {
                    bestByExercise[name] = candidate
                }
            }
        }

        let topLifts = bestByExercise.values
            .sorted {
                if $0.weightLb != $1.weightLb { return $0.weightLb > $1.weightLb }
                if $0.reps != $1.reps { return $0.reps > $1.reps }
                return $0.exerciseName < $1.exerciseName
            }
            .prefix(max(0, topLiftLimit))

        return TrialRecapSummary(
            workoutsLogged: inWindow.count,
            setsLogged: setsLogged,
            totalVolumeLbRep: volume,
            personalRecordCount: prs.count,
            topLifts: Array(topLifts),
            trialStartedAt: windowStart,
            trialExpiresAt: windowEnd
        )
    }

    /// Maps completed sessions into recap snapshots. Incomplete sessions are ignored.
    static func workoutSnapshots(from sessions: [WorkoutSession]) -> [TrialRecapWorkoutSnapshot] {
        sessions.compactMap { session in
            guard let completedAt = session.endTime else { return nil }
            var sets: [TrialRecapSetSnapshot] = []
            var lifts: [TrialRecapLiftSnapshot] = []
            for log in session.exerciseLogs {
                let name = log.workoutExercise.snapshot?.nameAtTimeOfLog
                    ?? log.workoutExercise.slotLabel
                for set in log.loggedSets {
                    sets.append(
                        TrialRecapSetSnapshot(
                            countsTowardVolume: set.countsTowardVolumeTotals,
                            volumeLoad: set.totalVolumeLoad
                        )
                    )
                    if set.countsTowardLoadPRMetrics, set.weight > 0, set.reps > 0 {
                        lifts.append(
                            TrialRecapLiftSnapshot(
                                exerciseName: name,
                                weightLb: set.weight,
                                reps: set.reps
                            )
                        )
                    }
                }
            }
            return TrialRecapWorkoutSnapshot(completedAt: completedAt, sets: sets, topLifts: lifts)
        }
    }

    static func personalRecordSnapshots(from events: [PersonalRecordEvent]) -> [TrialRecapPRSnapshot] {
        events.map {
            TrialRecapPRSnapshot(
                exerciseName: $0.exerciseName,
                kind: $0.kind.rawValue,
                value: $0.newValue,
                achievedAt: $0.timestamp
            )
        }
    }
}

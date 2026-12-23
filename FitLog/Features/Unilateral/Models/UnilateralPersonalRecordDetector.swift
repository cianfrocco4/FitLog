//
//  UnilateralPersonalRecordDetector.swift
//  FitLog
//
//  Per-side PR lookup computed from session history. Left and right records
//  never mix, and the SwiftData PR table stays unchanged (schema V6).
//

import Foundation

struct UnilateralSideRecord: Equatable, Sendable {
    var side: ExerciseSide
    var maxWeight: Double?
    var estimatedOneRM: Double?
    var maxSetVolume: Double?
    var bestRepsAtMaxWeight: Int?
}

enum UnilateralPersonalRecordDetector {
    static func records(
        exerciseId: UUID,
        sessions: [WorkoutSession],
        excludingSessionId: UUID? = nil
    ) -> [ExerciseSide: UnilateralSideRecord] {
        var result: [ExerciseSide: UnilateralSideRecord] = [:]
        for side in ExerciseSide.allCases {
            result[side] = bests(
                exerciseId: exerciseId,
                side: side,
                sessions: sessions,
                excludingSessionId: excludingSessionId
            )
        }
        return result
    }

    static func bests(
        exerciseId: UUID,
        side: ExerciseSide,
        sessions: [WorkoutSession],
        excludingSessionId: UUID? = nil
    ) -> UnilateralSideRecord {
        var maxWeight: Double?
        var estimatedOneRM: Double?
        var maxSetVolume: Double?
        var bestRepsAtMaxWeight: Int?

        for session in sessions where session.isCompleted && session.id != excludingSessionId {
            for log in session.exerciseLogs where log.workoutExercise.exerciseId == exerciseId {
                for set in log.loggedSets where set.countsTowardLoadPRMetrics {
                    guard let entry = set.unilateral else { continue }
                    let weight = entry.weight(for: side)
                    let reps = entry.reps(for: side)
                    guard reps > 0 else { continue }

                    if maxWeight == nil || weight > (maxWeight ?? 0) + 0.0001 {
                        maxWeight = weight
                        bestRepsAtMaxWeight = reps
                    } else if abs(weight - (maxWeight ?? 0)) <= 0.0001 {
                        bestRepsAtMaxWeight = max(bestRepsAtMaxWeight ?? 0, reps)
                    }

                    let oneRM = PersonalRecordDetector.epley(weight: weight, reps: reps)
                    if estimatedOneRM == nil || oneRM > (estimatedOneRM ?? 0) + 0.0001 {
                        estimatedOneRM = oneRM
                    }

                    let volume = weight * Double(reps)
                    if maxSetVolume == nil || volume > (maxSetVolume ?? 0) + 0.0001 {
                        maxSetVolume = volume
                    }
                }
            }
        }

        return UnilateralSideRecord(
            side: side,
            maxWeight: maxWeight,
            estimatedOneRM: estimatedOneRM,
            maxSetVolume: maxSetVolume,
            bestRepsAtMaxWeight: bestRepsAtMaxWeight
        )
    }

    /// Kinds beaten by `entry` on `side` versus prior completed sessions.
    static func kindsBeaten(
        entry: UnilateralSetEntry,
        side: ExerciseSide,
        exerciseId: UUID,
        priorSessions: [WorkoutSession],
        excludingSessionId: UUID? = nil
    ) -> [PersonalRecordEvent.Kind] {
        let prior = bests(
            exerciseId: exerciseId,
            side: side,
            sessions: priorSessions,
            excludingSessionId: excludingSessionId
        )
        let weight = entry.weight(for: side)
        let reps = entry.reps(for: side)
        guard reps > 0 else { return [] }

        var kinds: [PersonalRecordEvent.Kind] = []
        if let previous = prior.maxWeight {
            if weight > previous + 0.0001 { kinds.append(.maxWeight) }
        } else if weight > 0 {
            kinds.append(.maxWeight)
        }

        let oneRM = PersonalRecordDetector.epley(weight: weight, reps: reps)
        if let previous = prior.estimatedOneRM {
            if oneRM > previous + 0.0001 { kinds.append(.estimatedOneRM) }
        } else if oneRM > 0 {
            kinds.append(.estimatedOneRM)
        }

        let volume = weight * Double(reps)
        if let previous = prior.maxSetVolume {
            if volume > previous + 0.0001 { kinds.append(.maxVolumeSet) }
        } else if volume > 0 {
            kinds.append(.maxVolumeSet)
        }
        return kinds
    }

    /// Completed sessions strictly before `session`, plus earlier sets from the same session.
    static func priorSessions(
        before set: LoggedSet,
        log: ExerciseLog,
        session: WorkoutSession,
        completed: [WorkoutSession]
    ) -> [WorkoutSession] {
        let sessionTime = session.endTime ?? session.startTime
        var prior = completed.filter { other in
            guard other.id != session.id, other.isCompleted else { return false }
            return (other.endTime ?? other.startTime) < sessionTime
        }
        var earlierLogs: [ExerciseLog] = []
        for otherLog in session.exerciseLogs {
            if otherLog.id == log.id {
                var clipped = otherLog
                if let setIndex = otherLog.loggedSets.firstIndex(where: { $0.id == set.id }) {
                    clipped.loggedSets = Array(otherLog.loggedSets.prefix(setIndex))
                } else {
                    clipped.loggedSets = otherLog.loggedSets.filter { $0.timestamp < set.timestamp }
                }
                earlierLogs.append(clipped)
                break
            }
            earlierLogs.append(otherLog)
        }
        if earlierLogs.contains(where: { !$0.loggedSets.isEmpty }) {
            var clippedSession = session
            clippedSession.exerciseLogs = earlierLogs
            clippedSession.endTime = session.endTime ?? session.startTime
            prior.append(clippedSession)
        }
        return prior
    }

    static func compactPRCaption(
        records: [ExerciseSide: UnilateralSideRecord],
        unit: WeightDisplayUnit
    ) -> String? {
        let parts = ExerciseSide.allCases.compactMap { side -> String? in
            guard let record = records[side], let weight = record.maxWeight else { return nil }
            let display = WeightStoreConversion.displayValue(storedPounds: weight, unit: unit)
            let reps = record.bestRepsAtMaxWeight ?? 0
            let load = WeightStoreConversion.formatDisplay(display)
            if reps > 0 {
                return "\(side.displayName) PR \(load)×\(reps)"
            }
            return "\(side.displayName) PR \(load)"
        }
        guard !parts.isEmpty else { return nil }
        return parts.joined(separator: " · ")
    }
}

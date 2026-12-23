//
//  WorkoutCSVExportSnapshot.swift
//  FitLog
//
//  Lightweight Sendable copies of history rows used for free CSV export.
//  Built on the caller's actor (typically MainActor) so serialization can
//  run off the main thread without touching SwiftData models.
//

import Foundation

/// Frozen history payload for Hevy / Strong CSV generation.
struct WorkoutCSVExportPayload: Sendable {
    var sessions: [WorkoutCSVSessionSnapshot]
    var displayUnit: WeightDisplayUnit
    var format: WorkoutCSVExportFormat

    var hasExportableWorkouts: Bool {
        sessions.contains { session in
            session.logs.contains { log in
                log.sets.contains { set in
                    set.reps > 0 || (set.durationSec ?? 0) > 0
                }
            }
        }
    }

    static func make(
        sessions: [WorkoutSession],
        exerciseName: @Sendable (UUID) -> String?,
        displayUnit: WeightDisplayUnit,
        format: WorkoutCSVExportFormat
    ) -> WorkoutCSVExportPayload {
        WorkoutCSVExportPayload(
            sessions: sessions.map { WorkoutCSVSessionSnapshot.make($0, exerciseName: exerciseName) },
            displayUnit: displayUnit,
            format: format
        )
    }

    static func make(
        sessions: [WorkoutSession],
        exercisesById: [UUID: Exercise],
        displayUnit: WeightDisplayUnit,
        format: WorkoutCSVExportFormat
    ) -> WorkoutCSVExportPayload {
        make(
            sessions: sessions,
            exerciseName: { exercisesById[$0]?.name },
            displayUnit: displayUnit,
            format: format
        )
    }
}

struct WorkoutCSVSessionSnapshot: Sendable {
    var id: UUID
    var workoutName: String
    var startTime: Date
    var endTime: Date?
    var sessionNotes: String
    var logs: [WorkoutCSVLogSnapshot]

    static func make(
        _ session: WorkoutSession,
        exerciseName: (UUID) -> String?
    ) -> WorkoutCSVSessionSnapshot {
        WorkoutCSVSessionSnapshot(
            id: session.id,
            workoutName: session.workout.name,
            startTime: session.startTime,
            endTime: session.endTime,
            sessionNotes: session.sessionNotes,
            logs: session.exerciseLogs.map { WorkoutCSVLogSnapshot.make($0, exerciseName: exerciseName) }
        )
    }
}

struct WorkoutCSVLogSnapshot: Sendable {
    var exerciseName: String
    var notes: String
    var supersetId: String
    var sets: [WorkoutCSVSetSnapshot]

    static func make(
        _ log: ExerciseLog,
        exerciseName: (UUID) -> String?
    ) -> WorkoutCSVLogSnapshot {
        WorkoutCSVLogSnapshot(
            exerciseName: resolvedName(for: log, lookup: exerciseName),
            notes: log.notes,
            supersetId: log.supersetTag?.groupId.uuidString ?? "",
            sets: log.loggedSets.map(WorkoutCSVSetSnapshot.make)
        )
    }

    private static func resolvedName(
        for log: ExerciseLog,
        lookup: (UUID) -> String?
    ) -> String {
        if let id = log.workoutExercise.exerciseId, let name = lookup(id), !name.isEmpty {
            return name
        }
        if let snapshot = log.workoutExercise.snapshot?.nameAtTimeOfLog, !snapshot.isEmpty {
            return snapshot
        }
        let slot = log.workoutExercise.slotLabel
        return slot.isEmpty ? "Unknown Exercise" : slot
    }
}

struct WorkoutCSVSetSnapshot: Sendable {
    var weightPounds: Double
    var reps: Int
    /// Raw `ExerciseSetType` value so the snapshot stays Sendable without
    /// depending on domain-model concurrency annotations.
    var setTypeRawValue: String
    var rpe: Double?
    var durationSec: Int?
    var distanceM: Double?
    var dropSegments: [WorkoutCSVDropSegmentSnapshot]
    var unilateral: UnilateralSetEntry?

    var setType: ExerciseSetType {
        ExerciseSetType(rawValue: setTypeRawValue) ?? .working
    }

    static func make(_ set: LoggedSet) -> WorkoutCSVSetSnapshot {
        WorkoutCSVSetSnapshot(
            weightPounds: set.weight,
            reps: set.reps,
            setTypeRawValue: set.setType.rawValue,
            rpe: set.rpe,
            durationSec: set.cardioMetrics?.durationSec,
            distanceM: set.cardioMetrics?.distanceM,
            dropSegments: set.dropSegments.map {
                WorkoutCSVDropSegmentSnapshot(weightPounds: $0.weight, reps: $0.reps)
            },
            unilateral: set.unilateral
        )
    }
}

struct WorkoutCSVDropSegmentSnapshot: Sendable {
    var weightPounds: Double
    var reps: Int
}

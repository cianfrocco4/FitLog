//
//  SDExerciseLogV2.swift
//  FitLog
//

import Foundation
import SwiftData

@Model
final class SDExerciseLogV2 {
    var logId: UUID = UUID()
    var orderIndex: Int = 0
    var notes: String = ""
    var sessionRestOverrideSeconds: Int?
    /// Name of the exercise at time of logging (snapshot for history).
    var nameSnapshot: String = ""
    /// Slot label when this log came from a flexible slot.
    var slotLabelSnapshot: String = ""
    /// Exercise ID at time of logging for incremental PR queries.
    var exerciseIdSnapshot: UUID?
    /// Full JSON of the `WorkoutExercise` — preserves slot resolution, config, etc. for domain reconstruction.
    var workoutExerciseData: Data = Data()

    var session: SDWorkoutSessionV2?

    var exercise: SDExerciseV2?

    @Relationship(deleteRule: .cascade, inverse: \SDLoggedSetV2.log)
    var sets: [SDLoggedSetV2] = []

    init() {}

    init(
        logId: UUID,
        orderIndex: Int,
        notes: String,
        sessionRestOverrideSeconds: Int?,
        nameSnapshot: String,
        slotLabelSnapshot: String,
        exerciseIdSnapshot: UUID?,
        workoutExerciseData: Data
    ) {
        self.logId = logId
        self.orderIndex = orderIndex
        self.notes = notes
        self.sessionRestOverrideSeconds = sessionRestOverrideSeconds
        self.nameSnapshot = nameSnapshot
        self.slotLabelSnapshot = slotLabelSnapshot
        self.exerciseIdSnapshot = exerciseIdSnapshot
        self.workoutExerciseData = workoutExerciseData
    }

    func toDomain() -> ExerciseLog? {
        let decoded = Self.decodeWorkoutExercisePayload(workoutExerciseData)
        guard let we = decoded?.workoutExercise else { return nil }
        let sortedSets = sets.sorted { $0.orderIndex < $1.orderIndex }
        let loggedSets = sortedSets.map { $0.toDomain() }
        let mergedSets = Self.mergeUnilateralSets(
            loggedSets,
            sidecar: decoded?.unilateralSets ?? [:]
        )
        // Trust the persisted log flag. Leftover set payloads must not turn a
        // bilateral session back into unilateral logging after restore.
        let isUnilateral = decoded?.isUnilateral == true
        let restoredSets = isUnilateral ? mergedSets : mergedSets.map { set in
            var cleaned = set
            cleaned.unilateral = nil
            return cleaned
        }
        let restoredPrefill = isUnilateral ? (decoded?.prefilledSets ?? []) : (decoded?.prefilledSets ?? []).map { set in
            var cleaned = set
            cleaned.unilateral = nil
            return cleaned
        }
        return ExerciseLog(
            id: logId,
            workoutExercise: we,
            loggedSets: restoredSets,
            notes: notes,
            sessionRestOverrideSeconds: sessionRestOverrideSeconds,
            prefilledSets: restoredPrefill,
            prefilledSetCursor: decoded?.prefilledSetCursor ?? 0,
            supersetTag: decoded?.supersetTag,
            isUnilateral: isUnilateral
        )
    }

    static func from(_ log: ExerciseLog, orderIndex: Int) -> SDExerciseLogV2 {
        let weData = encodeWorkoutExercisePayload(log)
        let nameSnap: String
        let slotLabel: String
        let exerciseId: UUID?

        switch log.workoutExercise.resolution {
        case .concrete(let snap):
            nameSnap = snap.nameAtTimeOfLog
            slotLabel = ""
            exerciseId = snap.exerciseId
        case .flexible(let b):
            nameSnap = b.label
            slotLabel = b.label
            exerciseId = b.defaultExerciseId
        }

        let sd = SDExerciseLogV2(
            logId: log.id,
            orderIndex: orderIndex,
            notes: log.notes,
            sessionRestOverrideSeconds: log.sessionRestOverrideSeconds,
            nameSnapshot: nameSnap,
            slotLabelSnapshot: slotLabel,
            exerciseIdSnapshot: exerciseId,
            workoutExerciseData: weData
        )
        sd.sets = log.loggedSets.enumerated().map { idx, s in SDLoggedSetV2.from(s, orderIndex: idx) }
        return sd
    }

    /// Repeat-workout templates and superset tags live in the existing exercise JSON blob so the SwiftData schema stays put.
    /// Older rows are a bare `WorkoutExercise`. Rows with a prefill or superset tag wrap that exercise plus the extra fields.
    struct WorkoutExercisePayload: Codable {
        var workoutExercise: WorkoutExercise
        var prefilledSets: [LoggedSet]
        var prefilledSetCursor: Int
        var supersetTag: ExerciseSupersetTag?
        var isUnilateral: Bool
        var unilateralSets: [String: UnilateralSetEntry]

        init(
            workoutExercise: WorkoutExercise,
            prefilledSets: [LoggedSet],
            prefilledSetCursor: Int,
            supersetTag: ExerciseSupersetTag? = nil,
            isUnilateral: Bool = false,
            unilateralSets: [String: UnilateralSetEntry] = [:]
        ) {
            self.workoutExercise = workoutExercise
            self.prefilledSets = prefilledSets
            self.prefilledSetCursor = prefilledSetCursor
            self.supersetTag = supersetTag
            self.isUnilateral = isUnilateral
            self.unilateralSets = unilateralSets
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            workoutExercise = try container.decode(WorkoutExercise.self, forKey: .workoutExercise)
            prefilledSets = try container.decodeIfPresent([LoggedSet].self, forKey: .prefilledSets) ?? []
            prefilledSetCursor = try container.decodeIfPresent(Int.self, forKey: .prefilledSetCursor) ?? 0
            supersetTag = try container.decodeIfPresent(ExerciseSupersetTag.self, forKey: .supersetTag)
            isUnilateral = (try? container.decode(Bool.self, forKey: .isUnilateral)) ?? false
            unilateralSets = (try? container.decode([String: UnilateralSetEntry].self, forKey: .unilateralSets)) ?? [:]
        }

        func encode(to encoder: Encoder) throws {
            // Flatten WorkoutExercise keys so older builds can still decode history as a bare exercise.
            try workoutExercise.encode(to: encoder)
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(workoutExercise, forKey: .workoutExercise)
            try container.encode(prefilledSets, forKey: .prefilledSets)
            try container.encode(prefilledSetCursor, forKey: .prefilledSetCursor)
            try container.encodeIfPresent(supersetTag, forKey: .supersetTag)
            if isUnilateral {
                try container.encode(true, forKey: .isUnilateral)
            }
            if !unilateralSets.isEmpty {
                try container.encode(unilateralSets, forKey: .unilateralSets)
            }
        }

        private enum CodingKeys: String, CodingKey {
            case workoutExercise, prefilledSets, prefilledSetCursor, supersetTag, isUnilateral, unilateralSets
        }
    }

    /// Reads an optional top-level `supersetTag` from a flattened exercise blob.
    private struct SupersetTagSidecar: Codable {
        var supersetTag: ExerciseSupersetTag?
    }

    /// Reads optional unilateral keys from a flattened exercise blob.
    private struct UnilateralSidecar: Codable {
        var isUnilateral: Bool?
        var unilateralSets: [String: UnilateralSetEntry]?
    }

    static func decodeWorkoutExercisePayload(_ data: Data) -> (
        workoutExercise: WorkoutExercise,
        prefilledSets: [LoggedSet],
        prefilledSetCursor: Int,
        supersetTag: ExerciseSupersetTag?,
        isUnilateral: Bool,
        unilateralSets: [String: UnilateralSetEntry]
    )? {
        if let payload = versionedDecode(WorkoutExercisePayload.self, from: data) {
            return (
                payload.workoutExercise,
                payload.prefilledSets,
                payload.prefilledSetCursor,
                payload.supersetTag,
                payload.isUnilateral,
                payload.unilateralSets
            )
        }
        if let exercise = versionedDecode(WorkoutExercise.self, from: data) {
            let sidecar = versionedDecode(SupersetTagSidecar.self, from: data)
            let unilateral = versionedDecode(UnilateralSidecar.self, from: data)
            return (
                exercise,
                [],
                0,
                sidecar?.supersetTag,
                unilateral?.isUnilateral ?? false,
                unilateral?.unilateralSets ?? [:]
            )
        }
        return nil
    }

    private static func encodeWorkoutExercisePayload(_ log: ExerciseLog) -> Data {
        let unilateralSets = unilateralSetMap(from: log)
        let needsPayload = log.isUnilateral || !unilateralSets.isEmpty
        if log.prefilledSets.isEmpty && log.supersetTag == nil && !needsPayload {
            return versionedEncode(log.workoutExercise)
        }
        return versionedEncode(
            WorkoutExercisePayload(
                workoutExercise: log.workoutExercise,
                prefilledSets: log.prefilledSets,
                prefilledSetCursor: log.prefilledSetCursor,
                supersetTag: log.supersetTag,
                isUnilateral: log.isUnilateral,
                unilateralSets: unilateralSets
            )
        )
    }

    private static func unilateralSetMap(from log: ExerciseLog) -> [String: UnilateralSetEntry] {
        var map: [String: UnilateralSetEntry] = [:]
        for set in log.loggedSets {
            if let entry = set.unilateral {
                map[set.id.uuidString] = entry
            }
        }
        for set in log.prefilledSets {
            if let entry = set.unilateral {
                map[set.id.uuidString] = entry
            }
        }
        return map
    }

    private static func mergeUnilateralSets(
        _ sets: [LoggedSet],
        sidecar: [String: UnilateralSetEntry]
    ) -> [LoggedSet] {
        guard !sidecar.isEmpty else { return sets }
        return sets.map { set in
            guard set.unilateral == nil, let entry = sidecar[set.id.uuidString] else { return set }
            var merged = set
            merged.unilateral = entry
            return merged
        }
    }
}

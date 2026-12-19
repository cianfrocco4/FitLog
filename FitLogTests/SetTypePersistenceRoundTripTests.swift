//
//  SetTypePersistenceRoundTripTests.swift
//  FitLogTests
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite @MainActor
struct SetTypePersistenceRoundTripTests {

    @Test func warmupDropSetAndSupersetTag_surviveSwiftDataRoundTrip() throws {
        let groupId = UUID()
        let tag = ExerciseSupersetTag(groupId: groupId, orderInGroup: 1, kind: "superset")
        let warmup = LoggedSet(
            id: UUID(),
            weight: 135,
            reps: 8,
            restTime: 60,
            timestamp: Date(timeIntervalSince1970: 1_700_000_000),
            setType: .warmup
        )
        let drop = LoggedSet(
            id: UUID(),
            weight: 185,
            reps: 6,
            restTime: 90,
            timestamp: Date(timeIntervalSince1970: 1_700_000_100),
            setType: .dropSet,
            dropSegments: [DropSetSegment(weight: 155, reps: 5), DropSetSegment(weight: 135, reps: 6)]
        )
        let log = ExerciseLog(
            id: UUID(),
            workoutExercise: sampleWorkoutExercise(name: "Bench Press"),
            loggedSets: [warmup, drop],
            supersetTag: tag
        )

        let sd = SDExerciseLogV2.from(log, orderIndex: 0)
        let restored = try #require(sd.toDomain())
        #expect(restored.loggedSets.map(\.setType) == [.warmup, .dropSet])
        #expect(restored.loggedSets[1].dropSegments == drop.dropSegments)
        #expect(restored.supersetTag == tag)

        let container = try makeInMemoryContainer()
        let context = ModelContext(container)
        let session = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push", exercises: [log.workoutExercise]),
            startTime: Date(timeIntervalSince1970: 1_700_000_000),
            endTime: Date(timeIntervalSince1970: 1_700_003_600),
            exerciseLogs: [log]
        )
        context.insert(SDWorkoutSessionV2.from(session))
        try context.save()

        let fetched = try context.fetch(FetchDescriptor<SDWorkoutSessionV2>())
        let domain = try #require(fetched.first?.toDomain())
        #expect(domain.exerciseLogs[0].loggedSets.map(\.setType) == [.warmup, .dropSet])
        #expect(domain.exerciseLogs[0].loggedSets[1].dropSegments.count == 2)
        #expect(domain.exerciseLogs[0].supersetTag == tag)
        #expect(domain.supersetMembers(for: groupId).map(\.id) == [log.id])

        let persisted = try #require(fetched.first?.logs.first)
        let legacyExercise = try #require(versionedDecode(WorkoutExercise.self, from: persisted.workoutExerciseData))
        #expect(legacyExercise.id == log.workoutExercise.id)
    }

    @Test func legacyBareWorkoutExerciseBlob_decodesWithNilSupersetTag() throws {
        let workoutExercise = sampleWorkoutExercise(name: "Row")
        let sd = SDExerciseLogV2(
            logId: UUID(),
            orderIndex: 0,
            notes: "",
            sessionRestOverrideSeconds: nil,
            nameSnapshot: "Row",
            slotLabelSnapshot: "",
            exerciseIdSnapshot: workoutExercise.exerciseId,
            workoutExerciseData: versionedEncode(workoutExercise)
        )
        let decoded = try #require(SDExerciseLogV2.decodeWorkoutExercisePayload(sd.workoutExerciseData))
        #expect(decoded.supersetTag == nil)
        #expect(decoded.prefilledSets.isEmpty)
        let domain = try #require(sd.toDomain())
        #expect(domain.supersetTag == nil)
        #expect(domain.workoutExercise.id == workoutExercise.id)
    }

    @Test func prefillWrapperWithoutSupersetTag_preservesPrefill() throws {
        let workoutExercise = sampleWorkoutExercise(name: "Squat")
        let prefill = LoggedSet(
            id: UUID(),
            weight: 225,
            reps: 5,
            restTime: 180,
            timestamp: Date(timeIntervalSince1970: 1_700_100_000),
            setType: .working
        )
        let legacyPayload = LegacyPrefillPayload(
            workoutExercise: workoutExercise,
            prefilledSets: [prefill],
            prefilledSetCursor: 0
        )
        let sd = SDExerciseLogV2(
            logId: UUID(),
            orderIndex: 0,
            notes: "",
            sessionRestOverrideSeconds: nil,
            nameSnapshot: "Squat",
            slotLabelSnapshot: "",
            exerciseIdSnapshot: workoutExercise.exerciseId,
            workoutExerciseData: versionedEncode(legacyPayload)
        )
        let domain = try #require(sd.toDomain())
        #expect(domain.supersetTag == nil)
        #expect(domain.prefilledSets.map(\.weight) == [225])
        #expect(domain.prefilledSets.map(\.reps) == [5])
    }

    @Test func exerciseLogCodable_roundTripsSupersetTagAndLegacyNil() throws {
        let tag = ExerciseSupersetTag(groupId: UUID(), orderInGroup: 0, kind: "circuit")
        let log = ExerciseLog(
            id: UUID(),
            workoutExercise: sampleWorkoutExercise(name: "Press"),
            loggedSets: [],
            supersetTag: tag
        )
        let encoded = try JSONEncoder().encode(log)
        let decoded = try JSONDecoder().decode(ExerciseLog.self, from: encoded)
        #expect(decoded.supersetTag == tag)

        let legacyJSON = """
        {"id":"\(log.id.uuidString)","workoutExercise":\(String(data: try JSONEncoder().encode(log.workoutExercise), encoding: .utf8)!),"loggedSets":[]}
        """
        let legacy = try JSONDecoder().decode(ExerciseLog.self, from: Data(legacyJSON.utf8))
        #expect(legacy.supersetTag == nil)
    }

    @Test func dataTransferJSON_roundTripsSupersetTag() throws {
        let tag = ExerciseSupersetTag(groupId: UUID(), orderInGroup: 2, kind: "superset")
        let log = ExerciseLog(
            id: UUID(),
            workoutExercise: sampleWorkoutExercise(name: "Curl"),
            loggedSets: [
                LoggedSet(
                    id: UUID(),
                    weight: 40,
                    reps: 10,
                    restTime: 60,
                    timestamp: Date(timeIntervalSince1970: 1_700_200_000),
                    setType: .working
                )
            ],
            supersetTag: tag
        )
        let session = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Arms", exercises: [log.workoutExercise]),
            startTime: Date(timeIntervalSince1970: 1_700_200_000),
            endTime: Date(timeIntervalSince1970: 1_700_201_000),
            exerciseLogs: [log]
        )
        let snapshot = BackupSnapshot(
            schemaVersion: currentSchemaVersion,
            exercises: [],
            workouts: [],
            sessions: [session],
            program: TrainingProgramState.empty(anchorDayKey: "2026-12-19"),
            displayNames: [:]
        )
        let data = try DataTransferService.makeExportData(format: .json, snapshot: snapshot)
        let imported = try DataTransferService.importSnapshot(from: data, format: .json)
        #expect(imported.sessions.first?.exerciseLogs.first?.supersetTag == tag)
    }

    private func sampleWorkoutExercise(name: String) -> WorkoutExercise {
        WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: name)),
            recommendedSets: 3,
            recommendedReps: "8"
        )
    }

    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [config])
    }
}

/// Matches the pre-superset prefill wrapper so legacy blobs stay decodable.
private struct LegacyPrefillPayload: Codable {
    var workoutExercise: WorkoutExercise
    var prefilledSets: [LoggedSet]
    var prefilledSetCursor: Int
}

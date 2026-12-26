//
//  UserDefaultsExerciseSkipReasonStore.swift
//  FitLog
//
//  Local JSON store for skip / early-end reasons. Corrupt payloads return empty.
//

import Foundation
import os

private let skipReasonStoreLog = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.fitlog",
    category: "ExerciseSkipReason"
)

protocol ExerciseSkipReasonStoring: Sendable {
    func loadEnvelope() -> ExerciseSkipReasonEnvelopeV1
    func saveEnvelope(_ envelope: ExerciseSkipReasonEnvelopeV1) throws
    func loadRecords() -> [ExerciseSkipRecord]
    func append(_ record: ExerciseSkipRecord) throws
    func clear()
}

enum ExerciseSkipReasonStoreError: Error, Equatable {
    case encodingFailed
}

final class UserDefaultsExerciseSkipReasonStore: ExerciseSkipReasonStoring, @unchecked Sendable {
    static let storageKey = "fitlog.exerciseSkipReasons.v1"

    private let defaults: UserDefaults
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.encoder = JSONEncoder()
        self.decoder = JSONDecoder()
    }

    func loadEnvelope() -> ExerciseSkipReasonEnvelopeV1 {
        guard let data = defaults.data(forKey: Self.storageKey) else {
            return .empty
        }
        do {
            return try decoder.decode(ExerciseSkipReasonEnvelopeV1.self, from: data)
        } catch {
            skipReasonStoreLog.error("Skip reason payload unreadable; returning empty envelope")
            return .empty
        }
    }

    func saveEnvelope(_ envelope: ExerciseSkipReasonEnvelopeV1) throws {
        var payload = envelope
        payload.schemaVersion = ExerciseSkipReasonEnvelopeV1.currentSchemaVersion
        do {
            let data = try encoder.encode(payload)
            defaults.set(data, forKey: Self.storageKey)
        } catch {
            skipReasonStoreLog.error("Skip reason payload could not be encoded")
            throw ExerciseSkipReasonStoreError.encodingFailed
        }
    }

    func loadRecords() -> [ExerciseSkipRecord] {
        loadEnvelope().records
    }

    func append(_ record: ExerciseSkipRecord) throws {
        var envelope = loadEnvelope()
        envelope.records.removeAll {
            $0.sessionID == record.sessionID && $0.exerciseID == record.exerciseID
        }
        envelope.records.append(record)
        try saveEnvelope(envelope)
    }

    func clear() {
        defaults.removeObject(forKey: Self.storageKey)
    }
}

final class InMemoryExerciseSkipReasonStore: ExerciseSkipReasonStoring, @unchecked Sendable {
    private var envelope: ExerciseSkipReasonEnvelopeV1

    init(envelope: ExerciseSkipReasonEnvelopeV1 = .empty) {
        self.envelope = envelope
    }

    func loadEnvelope() -> ExerciseSkipReasonEnvelopeV1 {
        envelope
    }

    func saveEnvelope(_ envelope: ExerciseSkipReasonEnvelopeV1) throws {
        var payload = envelope
        payload.schemaVersion = ExerciseSkipReasonEnvelopeV1.currentSchemaVersion
        self.envelope = payload
    }

    func loadRecords() -> [ExerciseSkipRecord] {
        envelope.records
    }

    func append(_ record: ExerciseSkipRecord) throws {
        envelope.records.removeAll {
            $0.sessionID == record.sessionID && $0.exerciseID == record.exerciseID
        }
        envelope.records.append(record)
    }

    func clear() {
        envelope = .empty
    }
}

enum ExerciseSkipReasonLookup {
    static func records(
        from store: any ExerciseSkipReasonStoring = UserDefaultsExerciseSkipReasonStore()
    ) -> [ExerciseSkipRecord] {
        store.loadRecords()
    }

    static func excludesFromProgression(
        sessionID: UUID,
        exerciseID: UUID,
        store: any ExerciseSkipReasonStoring = UserDefaultsExerciseSkipReasonStore()
    ) -> Bool {
        ExerciseSkipProgressionFilter.excludesFromProgression(
            sessionID: sessionID,
            exerciseID: exerciseID,
            records: store.loadRecords()
        )
    }
}

//
//  UserDefaultsLimitationStore.swift
//  FitLog
//
//  Persists saved training limitations in UserDefaults JSON.
//  Corrupt or unreadable payloads return an empty envelope and never crash.
//

import Foundation
import os

private let limitationStoreLog = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.fitlog",
    category: "TrainingLimitations"
)

protocol LimitationStoring: Sendable {
    func load() -> [TrainingLimitation]
    func save(_ limitations: [TrainingLimitation]) throws
    func loadEnvelope() -> TrainingLimitationEnvelopeV1
    func saveEnvelope(_ envelope: TrainingLimitationEnvelopeV1) throws
}

extension LimitationStoring {
    func load() -> [TrainingLimitation] {
        loadEnvelope().limitations
    }

    func save(_ limitations: [TrainingLimitation]) throws {
        var envelope = loadEnvelope()
        envelope.limitations = limitations
        envelope.schemaVersion = TrainingLimitationEnvelopeV1.currentSchemaVersion
        try saveEnvelope(envelope)
    }
}

enum LimitationStoreError: Error, Equatable {
    case encodingFailed
}

final class UserDefaultsLimitationStore: LimitationStoring, @unchecked Sendable {
    static let storageKey = "fitlog.trainingLimitations.v1"

    private let defaults: UserDefaults
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.encoder = JSONEncoder()
        self.decoder = JSONDecoder()
    }

    func loadEnvelope() -> TrainingLimitationEnvelopeV1 {
        guard let data = defaults.data(forKey: Self.storageKey) else {
            return .empty
        }
        do {
            return try decoder.decode(TrainingLimitationEnvelopeV1.self, from: data)
        } catch {
            limitationStoreLog.error("Training limitations payload unreadable; returning empty envelope")
            return .empty
        }
    }

    func saveEnvelope(_ envelope: TrainingLimitationEnvelopeV1) throws {
        var payload = envelope
        payload.schemaVersion = TrainingLimitationEnvelopeV1.currentSchemaVersion
        do {
            let data = try encoder.encode(payload)
            defaults.set(data, forKey: Self.storageKey)
        } catch {
            limitationStoreLog.error("Training limitations payload could not be encoded")
            throw LimitationStoreError.encodingFailed
        }
    }

    func clear() {
        defaults.removeObject(forKey: Self.storageKey)
        defaults.removeObject(forKey: LimitationCopy.firstSaveNoticeShownKey)
    }
}

final class InMemoryLimitationStore: LimitationStoring, @unchecked Sendable {
    private var envelope: TrainingLimitationEnvelopeV1

    init(envelope: TrainingLimitationEnvelopeV1 = .empty) {
        self.envelope = envelope
    }

    func loadEnvelope() -> TrainingLimitationEnvelopeV1 {
        envelope
    }

    func saveEnvelope(_ envelope: TrainingLimitationEnvelopeV1) throws {
        var payload = envelope
        payload.schemaVersion = TrainingLimitationEnvelopeV1.currentSchemaVersion
        self.envelope = payload
    }
}

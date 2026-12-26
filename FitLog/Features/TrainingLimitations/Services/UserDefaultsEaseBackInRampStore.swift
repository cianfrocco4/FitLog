//
//  UserDefaultsEaseBackInRampStore.swift
//  FitLog
//
//  Local JSON store for the optional Ease back in ramp. Corrupt payloads
//  return an empty envelope and never crash.
//

import Foundation
import os

private let easeBackInStoreLog = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.fitlog",
    category: "EaseBackInRamp"
)

protocol EaseBackInRampStoring: Sendable {
    func loadEnvelope() -> EaseBackInRampEnvelopeV1
    func saveEnvelope(_ envelope: EaseBackInRampEnvelopeV1) throws
    func clear()
}

enum EaseBackInRampStoreError: Error, Equatable {
    case encodingFailed
}

final class UserDefaultsEaseBackInRampStore: EaseBackInRampStoring, @unchecked Sendable {
    static let storageKey = "fitlog.easeBackInRamp.v1"

    private let defaults: UserDefaults
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.encoder = JSONEncoder()
        self.decoder = JSONDecoder()
    }

    func loadEnvelope() -> EaseBackInRampEnvelopeV1 {
        guard let data = defaults.data(forKey: Self.storageKey) else {
            return .empty
        }
        do {
            return try decoder.decode(EaseBackInRampEnvelopeV1.self, from: data)
        } catch {
            easeBackInStoreLog.error("Ease back in payload unreadable; returning empty envelope")
            return .empty
        }
    }

    func saveEnvelope(_ envelope: EaseBackInRampEnvelopeV1) throws {
        var payload = envelope
        payload.schemaVersion = EaseBackInRampEnvelopeV1.currentSchemaVersion
        do {
            let data = try encoder.encode(payload)
            defaults.set(data, forKey: Self.storageKey)
        } catch {
            easeBackInStoreLog.error("Ease back in payload could not be encoded")
            throw EaseBackInRampStoreError.encodingFailed
        }
    }

    func clear() {
        defaults.removeObject(forKey: Self.storageKey)
    }
}

final class InMemoryEaseBackInRampStore: EaseBackInRampStoring, @unchecked Sendable {
    private var envelope: EaseBackInRampEnvelopeV1

    init(envelope: EaseBackInRampEnvelopeV1 = .empty) {
        self.envelope = envelope
    }

    func loadEnvelope() -> EaseBackInRampEnvelopeV1 {
        envelope
    }

    func saveEnvelope(_ envelope: EaseBackInRampEnvelopeV1) throws {
        var payload = envelope
        payload.schemaVersion = EaseBackInRampEnvelopeV1.currentSchemaVersion
        self.envelope = payload
    }

    func clear() {
        envelope = .empty
    }
}

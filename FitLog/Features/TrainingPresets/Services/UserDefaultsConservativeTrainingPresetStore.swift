//
//  UserDefaultsConservativeTrainingPresetStore.swift
//  FitLog
//
//  Local JSON store for optional conservative training presets.
//  Corrupt payloads return Off and never crash.
//

import Foundation
import os

private let conservativePresetStoreLog = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.fitlog",
    category: "ConservativeTrainingPresets"
)

protocol ConservativeTrainingPresetStoring: Sendable {
    func loadEnvelope() -> ConservativeTrainingPresetEnvelopeV1
    func saveEnvelope(_ envelope: ConservativeTrainingPresetEnvelopeV1) throws
    func clear()
}

enum ConservativeTrainingPresetStoreError: Error, Equatable {
    case encodingFailed
}

final class UserDefaultsConservativeTrainingPresetStore: ConservativeTrainingPresetStoring, @unchecked Sendable {
    static let storageKey = "fitlog.conservativeTrainingPreset.v1"

    private let defaults: UserDefaults
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.encoder = JSONEncoder()
        self.decoder = JSONDecoder()
    }

    func loadEnvelope() -> ConservativeTrainingPresetEnvelopeV1 {
        guard let data = defaults.data(forKey: Self.storageKey) else {
            return .empty
        }
        do {
            return try decoder.decode(ConservativeTrainingPresetEnvelopeV1.self, from: data)
        } catch {
            conservativePresetStoreLog.error("Conservative training preset payload unreadable; returning Off")
            return .empty
        }
    }

    func saveEnvelope(_ envelope: ConservativeTrainingPresetEnvelopeV1) throws {
        var payload = envelope
        payload.schemaVersion = ConservativeTrainingPresetEnvelopeV1.currentSchemaVersion
        if payload.kind == .off {
            payload.activatedAt = nil
        }
        do {
            let data = try encoder.encode(payload)
            defaults.set(data, forKey: Self.storageKey)
        } catch {
            conservativePresetStoreLog.error("Conservative training preset payload could not be encoded")
            throw ConservativeTrainingPresetStoreError.encodingFailed
        }
    }

    func clear() {
        defaults.removeObject(forKey: Self.storageKey)
    }
}

final class InMemoryConservativeTrainingPresetStore: ConservativeTrainingPresetStoring, @unchecked Sendable {
    private var envelope: ConservativeTrainingPresetEnvelopeV1

    init(envelope: ConservativeTrainingPresetEnvelopeV1 = .empty) {
        self.envelope = envelope
    }

    func loadEnvelope() -> ConservativeTrainingPresetEnvelopeV1 {
        envelope
    }

    func saveEnvelope(_ envelope: ConservativeTrainingPresetEnvelopeV1) throws {
        var payload = envelope
        payload.schemaVersion = ConservativeTrainingPresetEnvelopeV1.currentSchemaVersion
        if payload.kind == .off {
            payload.activatedAt = nil
        }
        self.envelope = payload
    }

    func clear() {
        envelope = .empty
    }
}

enum ConservativeTrainingPresetRuntime {
    static func currentKind(
        store: any ConservativeTrainingPresetStoring = UserDefaultsConservativeTrainingPresetStore()
    ) -> ConservativeTrainingPresetKind {
        store.loadEnvelope().kind
    }
}

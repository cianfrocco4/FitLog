//
//  UserDefaultsLoadIncrementStore.swift
//  FitLog
//
//  Versioned UserDefaults JSON store for per-equipment and per-exercise
//  load-increment overrides. Corrupt or future payloads recover to defaults.
//  Engines consume `currentConfiguration()` and never read UserDefaults.
//

import Foundation
import os

private let loadIncrementStoreLog = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.fitlog",
    category: "LoadIncrements"
)

enum LoadIncrementStoreError: Error, Equatable {
    case invalidIncrement
    case encodingFailed
}

struct LoadIncrementEnvelopeV1: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1

    var schemaVersion: Int
    var equipmentOverrides: [String: UnitAwareIncrement]
    var exerciseOverrides: [String: UnitAwareIncrement]

    static let empty = LoadIncrementEnvelopeV1(
        schemaVersion: currentSchemaVersion,
        equipmentOverrides: [:],
        exerciseOverrides: [:]
    )

    init(
        schemaVersion: Int = currentSchemaVersion,
        equipmentOverrides: [String: UnitAwareIncrement],
        exerciseOverrides: [String: UnitAwareIncrement]
    ) {
        self.schemaVersion = schemaVersion
        self.equipmentOverrides = equipmentOverrides
        self.exerciseOverrides = exerciseOverrides
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = (try? container.decode(Int.self, forKey: .schemaVersion)) ?? Self.currentSchemaVersion
        equipmentOverrides = (try? container.decode([String: UnitAwareIncrement].self, forKey: .equipmentOverrides)) ?? [:]
        exerciseOverrides = (try? container.decode([String: UnitAwareIncrement].self, forKey: .exerciseOverrides)) ?? [:]
    }
}

final class UserDefaultsLoadIncrementStore: @unchecked Sendable {
    static let storageKey = "fitlog.loadIncrements.v1"
    static let schemaVersion = LoadIncrementEnvelopeV1.currentSchemaVersion

    private let defaults: UserDefaults
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.encoder = JSONEncoder()
        self.decoder = JSONDecoder()
    }

    /// Pure snapshot for AdaptiveOverloadEngine / ProgressionAdvisor.
    func currentConfiguration() -> LoadIncrementConfiguration {
        configuration(from: loadEnvelope())
    }

    func loadEnvelope() -> LoadIncrementEnvelopeV1 {
        guard let data = defaults.data(forKey: Self.storageKey) else {
            return .empty
        }
        do {
            let envelope = try decoder.decode(LoadIncrementEnvelopeV1.self, from: data)
            guard envelope.schemaVersion == Self.schemaVersion else {
                loadIncrementStoreLog.error("Load increment payload schema \(envelope.schemaVersion) is unsupported; returning defaults")
                return .empty
            }
            return sanitized(envelope)
        } catch {
            loadIncrementStoreLog.error("Load increment payload unreadable; returning defaults")
            return .empty
        }
    }

    func equipmentOverride(
        for profile: LoadEquipmentProfile,
        unit: WeightDisplayUnit
    ) -> Double? {
        currentConfiguration().equipmentOverride(for: profile, unit: unit)
    }

    func exerciseOverride(
        for exerciseId: UUID,
        unit: WeightDisplayUnit
    ) -> Double? {
        currentConfiguration().exerciseOverride(for: exerciseId, unit: unit)
    }

    func setEquipmentOverride(
        _ increment: Double,
        for profile: LoadEquipmentProfile,
        unit: WeightDisplayUnit
    ) throws {
        try validate(increment)
        var envelope = loadEnvelope()
        var pair = envelope.equipmentOverrides[profile.rawValue] ?? UnitAwareIncrement()
        pair.set(increment, for: unit)
        envelope.equipmentOverrides[profile.rawValue] = pair
        try saveEnvelope(envelope)
    }

    func setExerciseOverride(
        _ increment: Double,
        for exerciseId: UUID,
        unit: WeightDisplayUnit
    ) throws {
        try validate(increment)
        var envelope = loadEnvelope()
        let key = exerciseId.uuidString
        var pair = envelope.exerciseOverrides[key] ?? UnitAwareIncrement()
        pair.set(increment, for: unit)
        envelope.exerciseOverrides[key] = pair
        try saveEnvelope(envelope)
    }

    func removeEquipmentOverride(
        for profile: LoadEquipmentProfile,
        unit: WeightDisplayUnit
    ) throws {
        var envelope = loadEnvelope()
        guard var pair = envelope.equipmentOverrides[profile.rawValue] else { return }
        pair.set(nil, for: unit)
        if pair.isEmpty {
            envelope.equipmentOverrides.removeValue(forKey: profile.rawValue)
        } else {
            envelope.equipmentOverrides[profile.rawValue] = pair
        }
        try saveEnvelope(envelope)
    }

    func removeExerciseOverride(
        for exerciseId: UUID,
        unit: WeightDisplayUnit
    ) throws {
        var envelope = loadEnvelope()
        let key = exerciseId.uuidString
        guard var pair = envelope.exerciseOverrides[key] else { return }
        pair.set(nil, for: unit)
        if pair.isEmpty {
            envelope.exerciseOverrides.removeValue(forKey: key)
        } else {
            envelope.exerciseOverrides[key] = pair
        }
        try saveEnvelope(envelope)
    }

    func resetAll() {
        defaults.removeObject(forKey: Self.storageKey)
    }

    // MARK: - Persistence

    private func saveEnvelope(_ envelope: LoadIncrementEnvelopeV1) throws {
        var payload = sanitized(envelope)
        payload.schemaVersion = Self.schemaVersion
        do {
            let data = try encoder.encode(payload)
            defaults.set(data, forKey: Self.storageKey)
        } catch {
            loadIncrementStoreLog.error("Load increment payload could not be encoded")
            throw LoadIncrementStoreError.encodingFailed
        }
    }

    private func validate(_ increment: Double) throws {
        guard LoadIncrementValidation.isValidIncrement(increment) else {
            throw LoadIncrementStoreError.invalidIncrement
        }
    }

    private func sanitized(_ envelope: LoadIncrementEnvelopeV1) -> LoadIncrementEnvelopeV1 {
        var equipment: [String: UnitAwareIncrement] = [:]
        for (key, pair) in envelope.equipmentOverrides {
            guard LoadEquipmentProfile(rawValue: key) != nil else { continue }
            let cleaned = sanitized(pair)
            if !cleaned.isEmpty {
                equipment[key] = cleaned
            }
        }
        var exercises: [String: UnitAwareIncrement] = [:]
        for (key, pair) in envelope.exerciseOverrides {
            guard UUID(uuidString: key) != nil else { continue }
            let cleaned = sanitized(pair)
            if !cleaned.isEmpty {
                exercises[key] = cleaned
            }
        }
        return LoadIncrementEnvelopeV1(
            schemaVersion: envelope.schemaVersion,
            equipmentOverrides: equipment,
            exerciseOverrides: exercises
        )
    }

    private func sanitized(_ pair: UnitAwareIncrement) -> UnitAwareIncrement {
        UnitAwareIncrement(
            pounds: LoadIncrementValidation.sanitizedIncrement(pair.pounds),
            kilograms: LoadIncrementValidation.sanitizedIncrement(pair.kilograms)
        )
    }

    private func configuration(from envelope: LoadIncrementEnvelopeV1) -> LoadIncrementConfiguration {
        var equipment: [LoadEquipmentProfile: UnitAwareIncrement] = [:]
        for (key, pair) in envelope.equipmentOverrides {
            guard let profile = LoadEquipmentProfile(rawValue: key) else { continue }
            equipment[profile] = pair
        }
        var exercises: [UUID: UnitAwareIncrement] = [:]
        for (key, pair) in envelope.exerciseOverrides {
            guard let id = UUID(uuidString: key) else { continue }
            exercises[id] = pair
        }
        return LoadIncrementConfiguration(
            equipmentOverrides: equipment,
            exerciseOverrides: exercises
        )
    }
}

//
//  LoadIncrementModels.swift
//  FitLog
//
//  Pure value types for equipment-aware load increments. Engines consume a
//  snapshot; they never read UserDefaults.
//

import Foundation

/// Loadable-implement profile used to pick a realistic gym increment.
enum LoadEquipmentProfile: String, Codable, CaseIterable, Sendable, Equatable {
    case barbell
    case dumbbell
    case cableMachineStack
    case kettlebell
    case smithPlateLoaded
    case bodyweightAssisted
    case fallback
}

enum LoadSnapMode: String, Sendable, Equatable {
    case nearest
    case floor
    case ceiling
}

/// Per-unit override pair. `lb` and `kg` are stored separately so they cannot collide.
struct UnitAwareIncrement: Codable, Equatable, Sendable {
    var pounds: Double?
    var kilograms: Double?

    func value(for unit: WeightDisplayUnit) -> Double? {
        switch unit {
        case .pounds: return pounds
        case .kilograms: return kilograms
        }
    }

    mutating func set(_ value: Double?, for unit: WeightDisplayUnit) {
        switch unit {
        case .pounds: pounds = value
        case .kilograms: kilograms = value
        }
    }

    var isEmpty: Bool {
        pounds == nil && kilograms == nil
    }
}

/// Pure snapshot of increment overrides. Empty maps mean "use equipment defaults".
struct LoadIncrementConfiguration: Equatable, Sendable {
    var equipmentOverrides: [LoadEquipmentProfile: UnitAwareIncrement]
    var exerciseOverrides: [UUID: UnitAwareIncrement]

    static let `default` = LoadIncrementConfiguration(
        equipmentOverrides: [:],
        exerciseOverrides: [:]
    )

    init(
        equipmentOverrides: [LoadEquipmentProfile: UnitAwareIncrement] = [:],
        exerciseOverrides: [UUID: UnitAwareIncrement] = [:]
    ) {
        self.equipmentOverrides = equipmentOverrides
        self.exerciseOverrides = exerciseOverrides
    }

    func equipmentOverride(for profile: LoadEquipmentProfile, unit: WeightDisplayUnit) -> Double? {
        equipmentOverrides[profile]?.value(for: unit)
    }

    func exerciseOverride(for exerciseId: UUID, unit: WeightDisplayUnit) -> Double? {
        exerciseOverrides[exerciseId]?.value(for: unit)
    }
}

enum LoadIncrementValidation {
    /// Positive, finite increments only. Zero, negative, NaN, and infinities are rejected.
    static func isValidIncrement(_ value: Double) -> Bool {
        value.isFinite && value > 0
    }

    static func sanitizedIncrement(_ value: Double?) -> Double? {
        guard let value, isValidIncrement(value) else { return nil }
        return value
    }
}

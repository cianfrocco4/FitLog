//
//  LoadIncrementSettingsPresentation.swift
//  FitLog
//
//  Pure presentation for More → Training → Load Increments. Engines still
//  consume `LoadIncrementConfiguration`; this file only formats rows and
//  validates editor input.
//

import Foundation

struct LoadIncrementExerciseChoice: Identifiable, Equatable, Sendable {
    let id: UUID
    let name: String
}

struct LoadIncrementEquipmentRowModel: Identifiable, Equatable, Sendable {
    var id: String { profile.rawValue }
    let profile: LoadEquipmentProfile
    let title: String
    let increment: Double
    let incrementLabel: String
    let isCustom: Bool
}

struct LoadIncrementExerciseOverrideRowModel: Identifiable, Equatable, Sendable {
    var id: UUID { exerciseId }
    let exerciseId: UUID
    let name: String
    let increment: Double?
    let incrementLabel: String
    let hasCurrentUnitOverride: Bool
}

enum LoadIncrementSettingsPresentation {
    static let screenTitle = "Load Increments"
    static let moreRowTitle = "Load increments"
    static let moreRowHint = "Opens per-equipment and per-exercise load increment overrides"
    static let resetTitle = "Reset to Defaults"
    static let resetConfirmTitle = "Reset load increments?"
    static let resetConfirmMessage = "Custom equipment and exercise increments will return to gym defaults."
    static let invalidIncrementMessage = "Enter a positive increment."

    static func equipmentTitle(for profile: LoadEquipmentProfile) -> String {
        switch profile {
        case .barbell: return "Barbell"
        case .dumbbell: return "Dumbbell"
        case .cableMachineStack: return "Cable & machine stack"
        case .kettlebell: return "Kettlebell"
        case .smithPlateLoaded: return "Smith & plate-loaded"
        case .bodyweightAssisted: return "Bodyweight & assisted"
        case .fallback: return "Other equipment"
        }
    }

    static func equipmentSubtitle(for profile: LoadEquipmentProfile) -> String {
        switch profile {
        case .barbell: return "Plate pairs on bars"
        case .dumbbell: return "Rack jumps"
        case .cableMachineStack: return "Selectorized stacks"
        case .kettlebell: return "Bell-to-bell jumps"
        case .smithPlateLoaded: return "Smith and plate-loaded machines"
        case .bodyweightAssisted: return "Added or assisted load"
        case .fallback: return "Unspecified implements"
        }
    }

    static func formatIncrement(_ value: Double, unit: WeightDisplayUnit) -> String {
        "\(WeightStoreConversion.formatPlateDisplay(value)) \(unit.shortLabel)"
    }

    static func parseIncrement(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard !trimmed.isEmpty, let value = Double(trimmed) else { return nil }
        guard LoadIncrementValidation.isValidIncrement(value) else { return nil }
        return value
    }

    static func displayedEquipmentIncrement(
        profile: LoadEquipmentProfile,
        unit: WeightDisplayUnit,
        configuration: LoadIncrementConfiguration
    ) -> (value: Double, isCustom: Bool) {
        if let override = LoadIncrementValidation.sanitizedIncrement(
            configuration.equipmentOverride(for: profile, unit: unit)
        ) {
            return (override, true)
        }
        return (EquipmentLoadIncrementResolver.defaultIncrement(for: profile, unit: unit), false)
    }

    static func equipmentRows(
        unit: WeightDisplayUnit,
        configuration: LoadIncrementConfiguration
    ) -> [LoadIncrementEquipmentRowModel] {
        LoadEquipmentProfile.allCases.map { profile in
            let displayed = displayedEquipmentIncrement(
                profile: profile,
                unit: unit,
                configuration: configuration
            )
            return LoadIncrementEquipmentRowModel(
                profile: profile,
                title: equipmentTitle(for: profile),
                increment: displayed.value,
                incrementLabel: formatIncrement(displayed.value, unit: unit),
                isCustom: displayed.isCustom
            )
        }
    }

    static func exerciseOverrideRows(
        unit: WeightDisplayUnit,
        configuration: LoadIncrementConfiguration,
        exercises: [LoadIncrementExerciseChoice]
    ) -> [LoadIncrementExerciseOverrideRowModel] {
        let names = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0.name) })
        return configuration.exerciseOverrides.keys.sorted { lhs, rhs in
            let left = names[lhs] ?? lhs.uuidString
            let right = names[rhs] ?? rhs.uuidString
            return left.localizedCaseInsensitiveCompare(right) == .orderedAscending
        }
        .compactMap { exerciseId in
            guard let pair = configuration.exerciseOverrides[exerciseId], !pair.isEmpty else {
                return nil
            }
            let current = LoadIncrementValidation.sanitizedIncrement(pair.value(for: unit))
            let label: String
            if let current {
                label = formatIncrement(current, unit: unit)
            } else {
                label = "Other unit"
            }
            return LoadIncrementExerciseOverrideRowModel(
                exerciseId: exerciseId,
                name: names[exerciseId] ?? "Removed exercise",
                increment: current,
                incrementLabel: label,
                hasCurrentUnitOverride: current != nil
            )
        }
    }

    static func addableExercises(
        exercises: [LoadIncrementExerciseChoice],
        configuration: LoadIncrementConfiguration,
        unit: WeightDisplayUnit,
        query: String
    ) -> [LoadIncrementExerciseChoice] {
        let overridden = Set(
            configuration.exerciseOverrides.compactMap { id, pair -> UUID? in
                LoadIncrementValidation.sanitizedIncrement(pair.value(for: unit)) == nil ? nil : id
            }
        )
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return exercises
            .filter { !overridden.contains($0.id) }
            .filter { q.isEmpty || $0.name.localizedCaseInsensitiveContains(q) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func hasAnyOverride(_ configuration: LoadIncrementConfiguration) -> Bool {
        !configuration.equipmentOverrides.isEmpty || !configuration.exerciseOverrides.isEmpty
    }
}

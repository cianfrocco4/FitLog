//
//  CSVExerciseMappingModels.swift
//  FitLog
//
//  Pre-commit exercise mapping values for competitor CSV import.
//  Pure Foundation types so unit tests can lock grouping without SwiftUI.
//

import Foundation

/// How an imported CSV exercise name lines up with the on-device library.
enum CSVExerciseMatchGroup: String, Equatable, Sendable, CaseIterable, Identifiable {
    case matched
    case suggested
    case unmatched

    var id: String { rawValue }

    var title: String {
        switch self {
        case .matched: return "Matched"
        case .suggested: return "Suggested"
        case .unmatched: return "Unmatched"
        }
    }
}

/// User- or system-chosen destination for one imported exercise name.
enum CSVExerciseMappingDecision: Equatable, Sendable {
    case link(exerciseID: UUID, displayName: String)
    case createCustom(displayName: String)

    var resolvedDisplayName: String {
        switch self {
        case .link(_, let displayName), .createCustom(let displayName):
            return displayName
        }
    }

    var isCustom: Bool {
        if case .createCustom = self { return true }
        return false
    }
}

/// One imported exercise name in the pre-commit mapping list.
struct CSVExerciseMappingRow: Equatable, Sendable, Identifiable {
    var id: String { importedNameKey }
    var importedName: String
    var importedNameKey: String
    var group: CSVExerciseMatchGroup
    var suggestedExerciseID: UUID?
    var suggestedExerciseName: String?
    var decision: CSVExerciseMappingDecision
    var isRemembered: Bool
    var isUserOverride: Bool

    var resolvedDisplayName: String { decision.resolvedDisplayName }

    var canAcceptSuggestion: Bool {
        group == .suggested && suggestedExerciseID != nil && !isAcceptedSuggestion
    }

    var isAcceptedSuggestion: Bool {
        guard let suggestedExerciseID else { return false }
        if case .link(let exerciseID, _) = decision {
            return exerciseID == suggestedExerciseID
        }
        return false
    }
}

/// In-memory override chosen in the preview sheet. Nothing is persisted until Import.
struct CSVExerciseMappingOverride: Equatable, Sendable {
    var importedName: String
    var decision: CSVExerciseMappingDecision
}

/// Persisted remap memory for one imported exercise name.
struct CSVExerciseRemapRecord: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case library
        case custom
    }

    var importedNameKey: String
    var importedDisplayName: String
    var kind: Kind
    var libraryExerciseID: UUID?
    var libraryExerciseName: String?
    var customDisplayName: String?

    var decision: CSVExerciseMappingDecision? {
        switch kind {
        case .library:
            guard let libraryExerciseID, let libraryExerciseName, !libraryExerciseName.isEmpty else {
                return nil
            }
            return .link(exerciseID: libraryExerciseID, displayName: libraryExerciseName)
        case .custom:
            let name = (customDisplayName ?? importedDisplayName)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return nil }
            return .createCustom(displayName: name)
        }
    }
}

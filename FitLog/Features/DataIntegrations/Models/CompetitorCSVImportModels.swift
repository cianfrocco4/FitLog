//
//  CompetitorCSVImportModels.swift
//  FitLog
//
//  Preview, warning, and detection values for Fitbod / JEFIT / Boostcamp CSV import.
//  Pure Foundation types so unit tests can lock the validation copy without SwiftUI.
//

import Foundation

/// One recoverable problem found while reading or validating a competitor CSV.
struct CSVImportWarning: Equatable, Sendable, Identifiable {
    var id: String { "\(rowNumber ?? 0)|\(message)" }
    /// 1-based source row, including the header when the warning is row-scoped.
    var rowNumber: Int?
    var message: String
}

/// Result of sniffing a CSV before the user commits an import.
struct CSVSourceDetection: Equatable, Sendable {
    /// Highest-confidence source, or nil when the file is unrecognized.
    var source: CSVWorkoutLogSource?
    /// Every source whose markers matched. More than one means the UI should offer a picker.
    var candidates: [CSVWorkoutLogSource]
    var isAmbiguous: Bool { candidates.count > 1 }
    /// True when JEFIT (or another unit-less file) needs the user to confirm lb vs kg.
    var needsWeightUnitChoice: Bool
}

/// Values the Import Preview & Validation sheet reads before SwiftData is mutated.
struct CompetitorCSVImportPreview: Equatable, Sendable {
    var source: CSVWorkoutLogSource
    var detection: CSVSourceDetection
    var summary: ThirdPartyCSVImportSummary
    var totalSets: Int
    var workoutsToImport: Int
    var duplicateWorkoutsSkipped: Int
    var warnings: [CSVImportWarning]
    var needsWeightUnitChoice: Bool
    var selectedWeightUnit: WeightDisplayUnit
    var mappingRows: [CSVExerciseMappingRow] = []

    var sourceName: String {
        DataImportPresentation.sourceDisplayName(source)
    }

    var canImport: Bool {
        workoutsToImport > 0
    }

    var mappingOverrides: [CSVExerciseMappingOverride] {
        mappingRows.filter(\.isUserOverride).map {
            CSVExerciseMappingOverride(importedName: $0.importedName, decision: $0.decision)
        }
    }
}

extension ThirdPartyCSVImportSummary: Equatable {
    static func == (lhs: ThirdPartyCSVImportSummary, rhs: ThirdPartyCSVImportSummary) -> Bool {
        lhs.source == rhs.source
            && lhs.sessionCount == rhs.sessionCount
            && lhs.linked == rhs.linked
            && lhs.custom == rhs.custom
            && lhs.skippedRows == rhs.skippedRows
            && lhs.unmatchedExerciseNames == rhs.unmatchedExerciseNames
            && lhs.importedExerciseNames == rhs.importedExerciseNames
            && lhs.dateRange == rhs.dateRange
            && lhs.sessions.map(\.id) == rhs.sessions.map(\.id)
    }
}

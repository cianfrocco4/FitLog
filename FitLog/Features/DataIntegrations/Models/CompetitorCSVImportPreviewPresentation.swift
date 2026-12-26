//
//  CompetitorCSVImportPreviewPresentation.swift
//  FitLog
//
//  Copy for the Import Preview & Validation sheet. Kept free of SwiftUI.
//

import Foundation

struct CompetitorCSVImportPreviewPresentation: Equatable {
    var source: CSVWorkoutLogSource
    var sourceName: String
    var title: String
    var workoutsToImport: Int
    var workoutsToImportLabel: String
    var totalSets: Int
    var totalSetsLabel: String
    var matched: Int
    var matchedLabel: String
    var newExercises: Int
    var newExercisesLabel: String
    var duplicatesSkipped: Int
    var duplicatesLabel: String
    var showsDuplicates: Bool
    var skippedRows: Int
    var skippedRowsLabel: String
    var showsSkippedRows: Bool
    var warningCount: Int
    var warningsLabel: String
    var showsWarnings: Bool
    var dateRangeText: String?
    var canImport: Bool
    var needsWeightUnitChoice: Bool
    var showsSourcePicker: Bool
    var candidateSources: [CSVWorkoutLogSource]
    var warnings: [CSVImportWarning]
    var mappingRows: [CSVExerciseMappingRow]
    var matchedMappingRows: [CSVExerciseMappingRow]
    var suggestedMappingRows: [CSVExerciseMappingRow]
    var unmatchedMappingRows: [CSVExerciseMappingRow]
    var showsMapping: Bool

    init(
        preview: CompetitorCSVImportPreview,
        locale: Locale = .current,
        calendar: Calendar = .current
    ) {
        source = preview.source
        sourceName = DataImportPresentation.sourceDisplayName(preview.source)
        title = DataImportPresentation.previewTitle(for: preview.source)
        workoutsToImport = preview.workoutsToImport
        workoutsToImportLabel = DataImportPresentation.workoutsToImportLabel(preview.workoutsToImport)
        totalSets = preview.totalSets
        totalSetsLabel = DataImportPresentation.totalSetsLabel(preview.totalSets)
        matched = preview.summary.linked
        matchedLabel = DataImportPresentation.matchedExercisesLabel(preview.summary.linked)
        newExercises = preview.summary.custom
        newExercisesLabel = DataImportPresentation.newExercisesLabel(preview.summary.custom)
        duplicatesSkipped = preview.duplicateWorkoutsSkipped
        duplicatesLabel = DataImportPresentation.duplicateWorkoutsLabel(preview.duplicateWorkoutsSkipped)
        showsDuplicates = preview.duplicateWorkoutsSkipped > 0
        skippedRows = preview.summary.skippedRows
        skippedRowsLabel = DataImportPresentation.skippedRowsLabel(preview.summary.skippedRows)
        showsSkippedRows = preview.summary.skippedRows > 0
        warningCount = preview.warnings.count
        warningsLabel = DataImportPresentation.warningsLabel(preview.warnings.count)
        showsWarnings = !preview.warnings.isEmpty
        dateRangeText = DataImportPresentation.formattedDateRange(
            preview.summary.dateRange,
            locale: locale,
            calendar: calendar
        )
        canImport = preview.canImport
        needsWeightUnitChoice = preview.needsWeightUnitChoice
        showsSourcePicker = preview.detection.isAmbiguous || preview.detection.candidates.count > 1
        candidateSources = preview.detection.candidates.filter { $0 != .fitlog }
        warnings = preview.warnings
        mappingRows = preview.mappingRows
        matchedMappingRows = preview.mappingRows.filter { $0.group == .matched }
        suggestedMappingRows = preview.mappingRows.filter { $0.group == .suggested }
        unmatchedMappingRows = preview.mappingRows.filter { $0.group == .unmatched }
        showsMapping = !preview.mappingRows.isEmpty
    }
}

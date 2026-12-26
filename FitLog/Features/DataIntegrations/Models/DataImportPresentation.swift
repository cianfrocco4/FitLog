//
//  DataImportPresentation.swift
//  FitLog
//
//  Copy and formatting for Data & Integrations import confirmation and the
//  Hevy / Strong post-import summary. Kept free of SwiftUI so unit tests can
//  lock the merge-versus-restore wording and summary labels.
//

import Foundation

enum DataImportPresentation {
    static let importSectionCaption =
        "Hevy, Strong, Fitbod, JEFIT, and Boostcamp CSV files merge workout history into \(AppBrand.name). Existing workouts, programs, and settings stay in place. \(AppBrand.name) CSV, JSON, and .fitlog files replace the data on this device."

    static let mergeConfirmTitle = "Merge imported history?"

    static func mergeConfirmMessage(source: CSVWorkoutLogSource) -> String {
        let name = sourceDisplayName(source)
        return "A local backup is saved first. This \(name) CSV merges imported workout history into \(AppBrand.name) without deleting existing workouts, programs, or settings."
    }

    static let mergeConfirmAction = "Merge history"

    static let restoreConfirmTitle = "Replace all data on this device?"

    static let restoreConfirmMessage =
        "A local backup is saved first. This \(AppBrand.name) CSV, JSON, or .fitlog file is a full restore and replaces your current exercises, workouts, history, programs, and display names."

    static let restoreConfirmAction = "Replace and import"

    static let restoreCompleteMessage =
        "Import complete. \(AppBrand.name) restored the selected snapshot."

    static func sourceDisplayName(_ source: CSVWorkoutLogSource) -> String {
        switch source {
        case .fitlog:
            return AppBrand.name
        case .hevy:
            return "Hevy"
        case .strong:
            return "Strong"
        case .fitbod:
            return "Fitbod"
        case .jefit:
            return "JEFIT"
        case .boostcamp:
            return "Boostcamp"
        }
    }

    static func summaryTitle(for source: CSVWorkoutLogSource) -> String {
        "Imported from \(sourceDisplayName(source))"
    }

    static func sessionCountLabel(_ count: Int) -> String {
        count == 1 ? "1 session" : "\(count) sessions"
    }

    static func linkedExercisesLabel(_ count: Int) -> String {
        count == 1 ? "1 linked exercise" : "\(count) linked exercises"
    }

    static func customExercisesLabel(_ count: Int) -> String {
        count == 1 ? "1 custom exercise" : "\(count) custom exercises"
    }

    static func skippedRowsLabel(_ count: Int) -> String {
        count == 1 ? "1 skipped row" : "\(count) skipped rows"
    }

    /// Abbreviated start–end dates. A single calendar day renders once.
    static func formattedDateRange(
        _ range: ClosedRange<Date>?,
        locale: Locale = .current,
        calendar: Calendar = .current
    ) -> String? {
        guard let range else { return nil }
        let start = formattedDay(range.lowerBound, locale: locale, calendar: calendar)
        if calendar.isDate(range.lowerBound, inSameDayAs: range.upperBound) {
            return start
        }
        let end = formattedDay(range.upperBound, locale: locale, calendar: calendar)
        return "\(start) – \(end)"
    }

    static func isThirdPartyCSV(_ data: Data, format: DataTransferFormat) -> Bool {
        thirdPartySource(in: data, format: format) != nil
    }

    static func thirdPartySource(in data: Data, format: DataTransferFormat) -> CSVWorkoutLogSource? {
        guard format == .csv, let source = DataTransferService.detectCSVSource(in: data) else {
            return nil
        }
        switch source {
        case .hevy, .strong, .fitbod, .jefit, .boostcamp:
            return source
        case .fitlog:
            return nil
        }
    }

    static func isCompetitorCSV(_ source: CSVWorkoutLogSource?) -> Bool {
        switch source {
        case .fitbod, .jefit, .boostcamp:
            return true
        case .hevy, .strong, .fitlog, nil:
            return false
        }
    }

    /// Hevy, Strong, Fitbod, JEFIT, and Boostcamp all use the pre-commit preview.
    static func usesImportPreview(_ source: CSVWorkoutLogSource?) -> Bool {
        switch source {
        case .hevy, .strong, .fitbod, .jefit, .boostcamp:
            return true
        case .fitlog, nil:
            return false
        }
    }

    static func previewTitle(for source: CSVWorkoutLogSource) -> String {
        "Import from \(sourceDisplayName(source))"
    }

    static func workoutsToImportLabel(_ count: Int) -> String {
        count == 1 ? "1 workout to import" : "\(count) workouts to import"
    }

    static func totalSetsLabel(_ count: Int) -> String {
        count == 1 ? "1 set" : "\(count) sets"
    }

    static func matchedExercisesLabel(_ count: Int) -> String {
        count == 1 ? "1 matched exercise" : "\(count) matched exercises"
    }

    static func newExercisesLabel(_ count: Int) -> String {
        count == 1 ? "1 new exercise" : "\(count) new exercises"
    }

    static func duplicateWorkoutsLabel(_ count: Int) -> String {
        count == 1 ? "1 duplicate workout skipped" : "\(count) duplicate workouts skipped"
    }

    static func warningsLabel(_ count: Int) -> String {
        count == 1 ? "1 row warning" : "\(count) row warnings"
    }

    static let previewImportAction = "Import"
    static let previewCancelAction = "Cancel"
    static let importSuccessMessage = "Workout history was merged. Existing workouts, programs, and settings were left in place."

    private static func formattedDay(_ date: Date, locale: Locale, calendar: Calendar) -> String {
        var style = Date.FormatStyle(date: .abbreviated, time: .omitted)
        style.locale = locale
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return date.formatted(style)
    }
}

/// Values the post-import summary sheet reads from a Hevy or Strong merge.
struct ThirdPartyCSVImportSummaryPresentation: Equatable {
    var source: CSVWorkoutLogSource
    var sourceName: String
    var title: String
    var sessionCount: Int
    var sessionCountLabel: String
    var linked: Int
    var linkedLabel: String
    var custom: Int
    var customLabel: String
    var skippedRows: Int
    var skippedRowsLabel: String
    var showsSkippedRows: Bool
    var dateRangeText: String?

    init(
        summary: ThirdPartyCSVImportSummary,
        locale: Locale = .current,
        calendar: Calendar = .current
    ) {
        source = summary.source
        sourceName = DataImportPresentation.sourceDisplayName(summary.source)
        title = DataImportPresentation.summaryTitle(for: summary.source)
        sessionCount = summary.sessionCount
        sessionCountLabel = DataImportPresentation.sessionCountLabel(summary.sessionCount)
        linked = summary.linked
        linkedLabel = DataImportPresentation.linkedExercisesLabel(summary.linked)
        custom = summary.custom
        customLabel = DataImportPresentation.customExercisesLabel(summary.custom)
        skippedRows = summary.skippedRows
        skippedRowsLabel = DataImportPresentation.skippedRowsLabel(summary.skippedRows)
        showsSkippedRows = summary.skippedRows > 0
        dateRangeText = DataImportPresentation.formattedDateRange(
            summary.dateRange,
            locale: locale,
            calendar: calendar
        )
    }
}

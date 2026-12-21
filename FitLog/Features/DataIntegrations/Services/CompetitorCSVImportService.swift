//
//  CompetitorCSVImportService.swift
//  FitLog
//
//  Offline parse, validation, preview, and summary assembly for Fitbod, JEFIT,
//  and Boostcamp CSVs. Persistence stays on the existing import merge path.
//

import Foundation

enum CompetitorCSVImportError: LocalizedError, Equatable {
    case unreadableFile
    case unrecognizedFormat
    case emptyImport

    var errorDescription: String? {
        switch self {
        case .unreadableFile:
            return "Could not read the selected file."
        case .unrecognizedFormat:
            return "The CSV file format is invalid."
        case .emptyImport:
            return "The selected file contains no importable rows."
        }
    }
}

enum CompetitorCSVImportService {
    static func preview(
        data: Data,
        library: [Exercise],
        existingSessionKeys: Set<String>,
        defaultUnit: WeightDisplayUnit,
        sourceOverride: CSVWorkoutLogSource? = nil
    ) throws -> CompetitorCSVImportPreview {
        let detection = CompetitorCSVFormatDetector.inspect(in: data)
        let source = sourceOverride ?? detection.source
        guard let source, source != .fitlog else {
            throw CompetitorCSVImportError.unrecognizedFormat
        }
        let parsed = try parse(data: data, source: source, library: library, defaultUnit: defaultUnit)
        let duplicateCount = parsed.summary.sessions.filter { session in
            existingSessionKeys.contains(
                DataTransferService.importedSessionIdentity(
                    start: session.startTime,
                    workoutName: session.workout.name
                )
            )
        }.count
        let totalSets = parsed.summary.sessions
            .flatMap(\.exerciseLogs)
            .reduce(0) { $0 + $1.loggedSets.count }
        return CompetitorCSVImportPreview(
            source: source,
            detection: detection,
            summary: parsed.summary,
            totalSets: totalSets,
            workoutsToImport: max(0, parsed.summary.sessions.count - duplicateCount),
            duplicateWorkoutsSkipped: duplicateCount,
            warnings: parsed.warnings,
            needsWeightUnitChoice: source == .jefit && parsed.needsWeightUnitChoice,
            selectedWeightUnit: defaultUnit
        )
    }

    static func importSummary(
        data: Data,
        library: [Exercise],
        defaultUnit: WeightDisplayUnit,
        sourceOverride: CSVWorkoutLogSource? = nil
    ) throws -> ThirdPartyCSVImportSummary {
        let detection = CompetitorCSVFormatDetector.inspect(in: data)
        let source = sourceOverride ?? detection.source ?? CompetitorCSVFormatDetector.detectCompetitor(in: data)
        guard let source, source == .fitbod || source == .jefit || source == .boostcamp else {
            throw DataTransferError.invalidCSV
        }
        do {
            let parsed = try parse(data: data, source: source, library: library, defaultUnit: defaultUnit)
            guard !parsed.summary.sessions.isEmpty else { throw DataTransferError.emptyImport }
            return parsed.summary
        } catch let error as CompetitorCSVImportError {
            switch error {
            case .unreadableFile:
                throw DataTransferError.unreadableFile
            case .unrecognizedFormat:
                throw DataTransferError.invalidCSV
            case .emptyImport:
                throw DataTransferError.emptyImport
            }
        }
    }

    // MARK: - Parse

    private struct ParsedFile {
        var summary: ThirdPartyCSVImportSummary
        var warnings: [CSVImportWarning]
        var needsWeightUnitChoice: Bool
    }

    private static func parse(
        data: Data,
        source: CSVWorkoutLogSource,
        library: [Exercise],
        defaultUnit: WeightDisplayUnit
    ) throws -> ParsedFile {
        guard var text = String(data: data, encoding: .utf8) else {
            throw CompetitorCSVImportError.unreadableFile
        }
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }

        let rows: [ImportedSetRow]
        let skipped: Int
        var warnings: [CSVImportWarning]
        var needsUnit = false

        switch source {
        case .fitbod:
            let document = RFC4180CSVReader.read(text)
            let result = FitbodCSVParser.parse(document: document, defaultUnit: defaultUnit)
            rows = result.rows
            skipped = result.skippedRows
            warnings = result.warnings
        case .jefit:
            let result = JEFITCSVParser.parse(text: text, defaultUnit: defaultUnit)
            rows = result.rows
            skipped = result.skippedRows
            warnings = result.warnings
            needsUnit = !result.fileDeclaresWeightUnit
        case .boostcamp:
            let document = RFC4180CSVReader.read(text)
            let result = BoostcampCSVParser.parse(document: document, defaultUnit: defaultUnit)
            rows = result.rows
            skipped = result.skippedRows
            warnings = result.warnings
        case .hevy, .strong:
            do {
                let summary = try DataTransferService.importThirdPartyCSV(
                    data,
                    library: library,
                    strongPlainWeightUnit: defaultUnit,
                    sourceOverride: source
                )
                return ParsedFile(summary: summary, warnings: [], needsWeightUnitChoice: false)
            } catch {
                throw CompetitorCSVImportError.emptyImport
            }
        case .fitlog:
            throw CompetitorCSVImportError.unrecognizedFormat
        }

        let summary = DataTransferService.assembleImportedSessions(
            source: source,
            rows: rows,
            skippedRows: skipped,
            library: library
        )
        if summary.sessions.isEmpty {
            throw CompetitorCSVImportError.emptyImport
        }
        return ParsedFile(summary: summary, warnings: warnings, needsWeightUnitChoice: needsUnit)
    }
}

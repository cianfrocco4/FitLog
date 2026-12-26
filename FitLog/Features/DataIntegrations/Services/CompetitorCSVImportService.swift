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
        sourceOverride: CSVWorkoutLogSource? = nil,
        mappingOverrides: [CSVExerciseMappingOverride] = [],
        remapStore: (any CSVExerciseRemapStoring)? = nil
    ) throws -> CompetitorCSVImportPreview {
        let detection = CompetitorCSVFormatDetector.inspect(in: data)
        let parsedSource: CSVWorkoutLogSource
        let parsed: ParsedFile
        if let sourceOverride {
            guard sourceOverride != .fitlog else { throw CompetitorCSVImportError.unrecognizedFormat }
            parsedSource = sourceOverride
            parsed = try parse(
                data: data,
                source: sourceOverride,
                library: library,
                defaultUnit: defaultUnit,
                mappingOverrides: mappingOverrides,
                remapStore: remapStore
            )
        } else {
            let resolved = try resolveParsedFile(
                data: data,
                detection: detection,
                library: library,
                defaultUnit: defaultUnit,
                mappingOverrides: mappingOverrides,
                remapStore: remapStore
            )
            parsedSource = resolved.source
            parsed = resolved.file
        }
        let source = parsedSource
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
            selectedWeightUnit: defaultUnit,
            mappingRows: parsed.mappingRows
        )
    }

    static func importSummary(
        data: Data,
        library: [Exercise],
        defaultUnit: WeightDisplayUnit,
        sourceOverride: CSVWorkoutLogSource? = nil,
        mappingOverrides: [CSVExerciseMappingOverride] = [],
        remapStore: (any CSVExerciseRemapStoring)? = nil
    ) throws -> ThirdPartyCSVImportSummary {
        do {
            if let sourceOverride {
                guard sourceOverride == .fitbod || sourceOverride == .jefit || sourceOverride == .boostcamp else {
                    throw CompetitorCSVImportError.unrecognizedFormat
                }
                let parsed = try parse(
                    data: data,
                    source: sourceOverride,
                    library: library,
                    defaultUnit: defaultUnit,
                    mappingOverrides: mappingOverrides,
                    remapStore: remapStore
                )
                guard !parsed.summary.sessions.isEmpty else { throw DataTransferError.emptyImport }
                return parsed.summary
            }
            let detection = CompetitorCSVFormatDetector.inspect(in: data)
            let resolved = try resolveParsedFile(
                data: data,
                detection: detection,
                library: library,
                defaultUnit: defaultUnit,
                mappingOverrides: mappingOverrides,
                remapStore: remapStore
            )
            guard resolved.source == .fitbod || resolved.source == .jefit || resolved.source == .boostcamp else {
                throw CompetitorCSVImportError.unrecognizedFormat
            }
            return resolved.file.summary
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
        var mappingRows: [CSVExerciseMappingRow]
    }

    /// When headers match more than one app, try each candidate until one produces sessions.
    private static func resolveParsedFile(
        data: Data,
        detection: CSVSourceDetection,
        library: [Exercise],
        defaultUnit: WeightDisplayUnit,
        mappingOverrides: [CSVExerciseMappingOverride],
        remapStore: (any CSVExerciseRemapStoring)?
    ) throws -> (source: CSVWorkoutLogSource, file: ParsedFile) {
        var order: [CSVWorkoutLogSource] = []
        if let preferred = detection.source, preferred != .fitlog {
            order.append(preferred)
        }
        for candidate in detection.candidates where candidate != .fitlog && !order.contains(candidate) {
            order.append(candidate)
        }
        guard !order.isEmpty else { throw CompetitorCSVImportError.unrecognizedFormat }

        var lastError: Error = CompetitorCSVImportError.emptyImport
        for source in order {
            do {
                let file = try parse(
                    data: data,
                    source: source,
                    library: library,
                    defaultUnit: defaultUnit,
                    mappingOverrides: mappingOverrides,
                    remapStore: remapStore
                )
                return (source, file)
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    private static func parse(
        data: Data,
        source: CSVWorkoutLogSource,
        library: [Exercise],
        defaultUnit: WeightDisplayUnit,
        mappingOverrides: [CSVExerciseMappingOverride],
        remapStore: (any CSVExerciseRemapStoring)?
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
                let parsed = try DataTransferService.parseHevyOrStrongRows(
                    data,
                    source: source,
                    strongPlainWeightUnit: defaultUnit
                )
                rows = parsed.rows
                skipped = parsed.skippedRows
                warnings = []
            } catch {
                throw CompetitorCSVImportError.emptyImport
            }
        case .fitlog:
            throw CompetitorCSVImportError.unrecognizedFormat
        }

        let mappingRows = CSVExerciseMappingService.classify(
            importedNames: CSVExerciseMappingService.uniqueImportedNames(from: rows),
            library: library,
            remapStore: remapStore,
            overrides: mappingOverrides
        )
        let summary = DataTransferService.assembleImportedSessions(
            source: source,
            rows: rows,
            skippedRows: skipped,
            library: library,
            mappingOverrides: mappingOverrides,
            remapStore: remapStore
        )
        if summary.sessions.isEmpty {
            throw CompetitorCSVImportError.emptyImport
        }
        return ParsedFile(
            summary: summary,
            warnings: warnings,
            needsWeightUnitChoice: needsUnit,
            mappingRows: mappingRows
        )
    }
}

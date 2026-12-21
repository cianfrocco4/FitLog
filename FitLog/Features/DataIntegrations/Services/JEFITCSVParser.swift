//
//  JEFITCSVParser.swift
//  FitLog
//
//  JEFIT CSV → normalized imported set rows.
//  Supports sectioned exports (`### WORKOUT SESSIONS ###` / `### EXERCISE LOGS ###`)
//  and flat tabular files (`date`, `ename`/`exercise`, `weight`, `reps`, `unit`, `note`).
//

import Foundation

enum JEFITCSVParser {
    struct ParseResult: Equatable, Sendable {
        var rows: [ImportedSetRow]
        var skippedRows: Int
        var warnings: [CSVImportWarning]
        var fileDeclaresWeightUnit: Bool
    }

    static func parse(
        text: String,
        defaultUnit: WeightDisplayUnit
    ) -> ParseResult {
        if CompetitorCSVFormatDetector.isJEFITSectioned(text) {
            return parseSectioned(text: text, defaultUnit: defaultUnit)
        }
        let document = RFC4180CSVReader.read(text)
        return parseFlat(document: document, defaultUnit: defaultUnit)
    }

    static func parse(
        data: Data,
        defaultUnit: WeightDisplayUnit
    ) -> ParseResult? {
        guard var text = String(data: data, encoding: .utf8) else { return nil }
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
        return parse(text: text, defaultUnit: defaultUnit)
    }

    // MARK: - Sectioned

    private static func parseSectioned(text: String, defaultUnit: WeightDisplayUnit) -> ParseResult {
        let sections = splitSections(text)
        var warnings: [CSVImportWarning] = []
        var skipped = 0
        var rows: [ImportedSetRow] = []

        let sessionTable = sections["workout sessions"].map { RFC4180CSVReader.read($0) }
        let logTable = sections["exercise logs"].map { RFC4180CSVReader.read($0) }
        if let sessionTable { warnings.append(contentsOf: sessionTable.warnings) }
        if let logTable { warnings.append(contentsOf: logTable.warnings) }

        var sessions: [String: SessionMeta] = [:]
        if let sessionTable, let headerRecord = sessionTable.records.first {
            let header = RFC4180CSVReader.headerMap(headerRecord.fields)
            for record in sessionTable.records.dropFirst() {
                let id = RFC4180CSVReader.column(record.fields, header, "_id", "id", "row_id")
                guard !id.isEmpty else {
                    skipped += 1
                    warnings.append(CSVImportWarning(rowNumber: record.rowNumber, message: "Workout session is missing an id."))
                    continue
                }
                let start = sessionStart(record.fields, header: header)
                guard let start else {
                    skipped += 1
                    warnings.append(CSVImportWarning(rowNumber: record.rowNumber, message: "Workout session has an unrecognized date."))
                    continue
                }
                let duration = CompetitorCSVValueParser.parseOptionalDouble(
                    RFC4180CSVReader.column(record.fields, header, "total_time", "duration")
                ) ?? 0
                let name = RFC4180CSVReader.column(record.fields, header, "ename", "name", "workout", "workout name")
                sessions[id] = SessionMeta(
                    start: start,
                    duration: duration > 0 ? duration : nil,
                    workoutName: name.isEmpty ? "JEFIT Workout" : name
                )
            }
        }

        guard let logTable, let headerRecord = logTable.records.first else {
            warnings.append(CSVImportWarning(rowNumber: nil, message: "JEFIT export is missing the exercise logs section."))
            return ParseResult(rows: [], skippedRows: skipped, warnings: warnings, fileDeclaresWeightUnit: false)
        }

        let header = RFC4180CSVReader.headerMap(headerRecord.fields)
        let fileHasUnit = RFC4180CSVReader.hasAnyHeader(header, "weight_unit", "weight unit", "unit")
        for record in logTable.records.dropFirst() {
            let exercise = RFC4180CSVReader.column(record.fields, header, "ename", "exercise", "exercise name")
            guard !exercise.isEmpty else {
                skipped += 1
                warnings.append(CSVImportWarning(rowNumber: record.rowNumber, message: "Missing exercise name."))
                continue
            }
            let sessionID = RFC4180CSVReader.column(record.fields, header, "belongsession", "session", "session_id")
            let meta: SessionMeta
            if let found = sessions[sessionID] {
                meta = found
            } else if let date = CompetitorCSVDateParser.parse(
                RFC4180CSVReader.column(record.fields, header, "mydate", "date")
            ) {
                meta = SessionMeta(start: date, duration: nil, workoutName: "JEFIT Workout")
            } else {
                skipped += 1
                warnings.append(CSVImportWarning(rowNumber: record.rowNumber, message: "Exercise log is not linked to a dated workout."))
                continue
            }

            let unit = CompetitorCSVValueParser.parseWeightUnit(
                RFC4180CSVReader.column(record.fields, header, "weight_unit", "weight unit", "unit")
            ) ?? defaultUnit
            let notes = RFC4180CSVReader.column(record.fields, header, "note", "notes", "logs_note")
            let packed = RFC4180CSVReader.column(record.fields, header, "logs")
            if !packed.isEmpty {
                let unpacked = unpackLogs(packed)
                if unpacked.sets.isEmpty {
                    skipped += 1
                    warnings.append(CSVImportWarning(rowNumber: record.rowNumber, message: "No parseable sets in logs."))
                    warnings.append(contentsOf: unpacked.warnings.map {
                        CSVImportWarning(rowNumber: record.rowNumber, message: $0)
                    })
                    continue
                }
                warnings.append(contentsOf: unpacked.warnings.map {
                    CSVImportWarning(rowNumber: record.rowNumber, message: $0)
                })
                for (index, set) in unpacked.sets.enumerated() {
                    guard let pounds = CompetitorCSVValueParser.storedPounds(from: String(set.weight), unit: unit) else {
                        skipped += 1
                        continue
                    }
                    rows.append(
                        ImportedSetRow(
                            date: meta.start,
                            endTime: meta.endTime,
                            workoutName: meta.workoutName,
                            exerciseName: exercise,
                            weight: pounds,
                            unit: unit,
                            reps: set.reps,
                            setType: .working,
                            rpe: nil,
                            setOrder: index + 1,
                            notes: notes,
                            cardioMetrics: nil
                        )
                    )
                }
                continue
            }

            // Some sectioned exports flatten weight/reps instead of packing `logs`.
            switch flatSet(record: record, header: header, date: meta.start, endTime: meta.endTime, workoutName: meta.workoutName, exercise: exercise, unit: unit, notes: notes) {
            case .row(let imported):
                rows.append(imported)
            case .skip(let warning):
                skipped += 1
                warnings.append(warning)
            }
        }

        return ParseResult(
            rows: rows,
            skippedRows: skipped,
            warnings: warnings,
            fileDeclaresWeightUnit: fileHasUnit
        )
    }

    // MARK: - Flat

    private static func parseFlat(
        document: RFC4180CSVReader.Document,
        defaultUnit: WeightDisplayUnit
    ) -> ParseResult {
        guard let headerRecord = document.records.first else {
            return ParseResult(rows: [], skippedRows: 0, warnings: document.warnings, fileDeclaresWeightUnit: false)
        }
        let header = RFC4180CSVReader.headerMap(headerRecord.fields)
        let fileHasUnit = RFC4180CSVReader.hasAnyHeader(header, "weight_unit", "weight unit", "unit")
        var rows: [ImportedSetRow] = []
        var skipped = 0
        var warnings = document.warnings

        for record in document.records.dropFirst() {
            let exercise = RFC4180CSVReader.column(record.fields, header, "ename", "exercise", "exercise name")
            let dateText = RFC4180CSVReader.column(record.fields, header, "date", "mydate", "start_time")
            guard !exercise.isEmpty else {
                skipped += 1
                warnings.append(CSVImportWarning(rowNumber: record.rowNumber, message: "Missing exercise name."))
                continue
            }
            guard let date = CompetitorCSVDateParser.parse(dateText) else {
                skipped += 1
                warnings.append(CSVImportWarning(rowNumber: record.rowNumber, message: "Unrecognized date \"\(dateText)\"."))
                continue
            }
            let unit = CompetitorCSVValueParser.parseWeightUnit(
                RFC4180CSVReader.column(record.fields, header, "unit", "weight_unit", "weight unit")
            ) ?? defaultUnit
            let workout = RFC4180CSVReader.column(record.fields, header, "workout", "workout name", "routine")
            let workoutName = workout.isEmpty ? "JEFIT Workout" : workout
            let notes = RFC4180CSVReader.column(record.fields, header, "note", "notes")
            let packed = RFC4180CSVReader.column(record.fields, header, "logs")
            if !packed.isEmpty {
                let unpacked = unpackLogs(packed)
                if unpacked.sets.isEmpty {
                    skipped += 1
                    warnings.append(CSVImportWarning(rowNumber: record.rowNumber, message: "No parseable sets in logs."))
                    continue
                }
                for (index, set) in unpacked.sets.enumerated() {
                    guard let pounds = CompetitorCSVValueParser.storedPounds(from: String(set.weight), unit: unit) else {
                        skipped += 1
                        continue
                    }
                    rows.append(
                        ImportedSetRow(
                            date: date,
                            endTime: nil,
                            workoutName: workoutName,
                            exerciseName: exercise,
                            weight: pounds,
                            unit: unit,
                            reps: set.reps,
                            setType: .working,
                            rpe: nil,
                            setOrder: index + 1,
                            notes: notes,
                            cardioMetrics: nil
                        )
                    )
                }
                continue
            }

            switch flatSet(
                record: record,
                header: header,
                date: date,
                endTime: nil,
                workoutName: workoutName,
                exercise: exercise,
                unit: unit,
                notes: notes
            ) {
            case .row(let imported):
                rows.append(imported)
            case .skip(let warning):
                skipped += 1
                warnings.append(warning)
            }
        }

        return ParseResult(
            rows: splitDateOnlySessions(rows),
            skippedRows: skipped,
            warnings: warnings,
            fileDeclaresWeightUnit: fileHasUnit
        )
    }

    /// Date-only flat exports stamp every set at midnight. A repeated exercise on
    /// that stamp starts the next session so two same-day workouts stay separate.
    static func splitDateOnlySessions(_ rows: [ImportedSetRow]) -> [ImportedSetRow] {
        var output: [ImportedSetRow] = []
        var sessionIndexByDay: [String: Int] = [:]
        var exercisesInSession: [String: Set<String>] = [:]
        var lastExerciseByDay: [String: String] = [:]

        for row in rows {
            let day = dayKey(row.date)
            let dateOnly = Calendar.current.component(.hour, from: row.date) == 0
                && Calendar.current.component(.minute, from: row.date) == 0
                && Calendar.current.component(.second, from: row.date) == 0
                && row.endTime == nil
            guard dateOnly else {
                output.append(row)
                continue
            }

            let exerciseKey = ExerciseNameResolution.normalizationKey(row.exerciseName)
            var index = sessionIndexByDay[day, default: 0]
            var seen = exercisesInSession[day, default: []]
            let lastExercise = lastExerciseByDay[day]
            // Consecutive sets of the same lift stay in the current session.
            // A lift that returns after a different exercise starts the next workout.
            if seen.contains(exerciseKey), lastExercise != exerciseKey {
                index += 1
                seen = []
            }
            seen.insert(exerciseKey)
            sessionIndexByDay[day] = index
            exercisesInSession[day] = seen
            lastExerciseByDay[day] = exerciseKey

            var adjusted = row
            if index > 0 {
                adjusted.date = row.date.addingTimeInterval(TimeInterval(index))
            }
            output.append(adjusted)
        }
        return output
    }

    private static func dayKey(_ date: Date) -> String {
        let calendar = Calendar.current
        let year = calendar.component(.year, from: date)
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    // MARK: - Helpers

    private struct SessionMeta {
        var start: Date
        var duration: TimeInterval?
        var workoutName: String
        var endTime: Date? {
            guard let duration, duration > 0 else { return nil }
            return start.addingTimeInterval(duration)
        }
    }

    private enum RowParse {
        case row(ImportedSetRow)
        case skip(CSVImportWarning)
    }

    private static func sessionStart(_ row: [String], header: [String: Int]) -> Date? {
        let start = RFC4180CSVReader.column(row, header, "starttime", "start_time")
        if let date = CompetitorCSVDateParser.parse(start) { return date }
        let typo = RFC4180CSVReader.column(row, header, "starttimie")
        if let date = CompetitorCSVDateParser.parse(typo) { return date }
        let end = RFC4180CSVReader.column(row, header, "endtime", "end_time")
        if let date = CompetitorCSVDateParser.parse(end) { return date }
        return CompetitorCSVDateParser.parse(RFC4180CSVReader.column(row, header, "mydate", "date"))
    }

    private static func flatSet(
        record: RFC4180CSVReader.Record,
        header: [String: Int],
        date: Date,
        endTime: Date?,
        workoutName: String,
        exercise: String,
        unit: WeightDisplayUnit,
        notes: String
    ) -> RowParse {
        let repsRaw = RFC4180CSVReader.column(record.fields, header, "reps")
        guard let reps = CompetitorCSVValueParser.parseReps(repsRaw) else {
            return .skip(CSVImportWarning(rowNumber: record.rowNumber, message: "Missing or invalid reps."))
        }
        let weightCell = RFC4180CSVReader.column(record.fields, header, "weight", "weight_kg", "weight_lbs")
        let resolvedUnit: WeightDisplayUnit
        if header["weight_kg"] != nil, header["weight"] == nil {
            resolvedUnit = .kilograms
        } else if header["weight_lbs"] != nil, header["weight"] == nil {
            resolvedUnit = .pounds
        } else {
            resolvedUnit = unit
        }
        guard let pounds = CompetitorCSVValueParser.storedPounds(from: weightCell, unit: resolvedUnit) else {
            return .skip(CSVImportWarning(rowNumber: record.rowNumber, message: "Non-numeric weight."))
        }
        return .row(
            ImportedSetRow(
                date: date,
                endTime: endTime,
                workoutName: workoutName,
                exerciseName: exercise,
                weight: pounds,
                unit: resolvedUnit,
                reps: reps,
                setType: .working,
                rpe: CompetitorCSVValueParser.parseRPE(RFC4180CSVReader.column(record.fields, header, "rpe")),
                setOrder: CompetitorCSVValueParser.parseOptionalInt(
                    RFC4180CSVReader.column(record.fields, header, "set", "set order", "set_index")
                ),
                notes: notes,
                cardioMetrics: nil
            )
        )
    }

    struct UnpackedLogs {
        var sets: [(weight: Double, reps: Int)]
        var warnings: [String]
    }

    /// Splits `135x10,135x10` / `135 x 10` / `0x8` payloads into sets.
    static func unpackLogs(_ raw: String) -> UnpackedLogs {
        var sets: [(weight: Double, reps: Int)] = []
        var warnings: [String] = []
        let tokens = raw.split(separator: ",", omittingEmptySubsequences: false)
        for token in tokens {
            let piece = token.trimmingCharacters(in: .whitespacesAndNewlines)
            if piece.isEmpty { continue }
            let parts = piece.split(whereSeparator: { $0 == "x" || $0 == "X" || $0 == "×" })
            guard parts.count == 2,
                  let weight = CompetitorCSVValueParser.parseStrictWeight(String(parts[0])),
                  let reps = CompetitorCSVValueParser.parseReps(String(parts[1]))
            else {
                warnings.append("Malformed set token \"\(piece)\".")
                continue
            }
            sets.append((weight, reps))
        }
        return UnpackedLogs(sets: sets, warnings: warnings)
    }

    /// Splits a JEFIT composite file into named CSV blocks keyed by lowercased section title.
    static func splitSections(_ text: String) -> [String: String] {
        var sections: [String: String] = [:]
        var currentName: String?
        var currentLines: [String] = []

        func flush() {
            guard let currentName else { return }
            let body = currentLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !body.isEmpty {
                sections[currentName] = body
            }
        }

        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("###"), trimmed.hasSuffix("###"), trimmed.count > 6 {
                flush()
                let inner = trimmed
                    .trimmingCharacters(in: CharacterSet(charactersIn: "#"))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
                currentName = inner
                currentLines = []
                continue
            }
            if trimmed.hasPrefix("######") {
                flush()
                currentName = nil
                currentLines = []
                continue
            }
            if currentName != nil {
                currentLines.append(line)
            }
        }
        flush()
        return sections
    }
}

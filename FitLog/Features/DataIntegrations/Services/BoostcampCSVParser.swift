//
//  BoostcampCSVParser.swift
//  FitLog
//
//  Boostcamp CSV → normalized imported set rows.
//  Accepts Date / Workout Date, Program / Workout Name, Exercise / Exercise Name,
//  Set / Set Order, Weight, Weight Unit / Unit, Reps, RPE / RIR, and Notes.
//

import Foundation

enum BoostcampCSVParser {
    struct ParseResult: Equatable, Sendable {
        var rows: [ImportedSetRow]
        var skippedRows: Int
        var warnings: [CSVImportWarning]
    }

    static func parse(
        document: RFC4180CSVReader.Document,
        defaultUnit: WeightDisplayUnit
    ) -> ParseResult {
        guard let headerRecord = document.records.first else {
            return ParseResult(rows: [], skippedRows: 0, warnings: document.warnings)
        }
        let header = RFC4180CSVReader.headerMap(headerRecord.fields)
        var rows: [ImportedSetRow] = []
        var skipped = 0
        var warnings = document.warnings

        for record in document.records.dropFirst() {
            switch parseRow(record, header: header, defaultUnit: defaultUnit) {
            case .row(let imported):
                rows.append(imported)
            case .skip(let warning):
                skipped += 1
                warnings.append(warning)
            }
        }
        return ParseResult(rows: rows, skippedRows: skipped, warnings: warnings)
    }

    private enum RowParse {
        case row(ImportedSetRow)
        case skip(CSVImportWarning)
    }

    private static func parseRow(
        _ record: RFC4180CSVReader.Record,
        header: [String: Int],
        defaultUnit: WeightDisplayUnit
    ) -> RowParse {
        let exercise = RFC4180CSVReader.column(record.fields, header, "exercise name", "exercise")
        let dateText = RFC4180CSVReader.column(record.fields, header, "workout date", "date")
        guard !exercise.isEmpty else {
            return .skip(CSVImportWarning(rowNumber: record.rowNumber, message: "Missing exercise name."))
        }
        guard let date = CompetitorCSVDateParser.parse(dateText) else {
            return .skip(CSVImportWarning(rowNumber: record.rowNumber, message: "Unrecognized date \"\(dateText)\"."))
        }
        guard let reps = CompetitorCSVValueParser.parseReps(
            RFC4180CSVReader.column(record.fields, header, "reps")
        ) else {
            return .skip(CSVImportWarning(rowNumber: record.rowNumber, message: "Missing or invalid reps."))
        }

        let unit = resolvedUnit(record.fields, header: header, defaultUnit: defaultUnit)
        let weightCell = weightCell(record.fields, header: header)
        guard let pounds = CompetitorCSVValueParser.storedPounds(from: weightCell, unit: unit) else {
            return .skip(CSVImportWarning(rowNumber: record.rowNumber, message: "Non-numeric weight."))
        }

        let workoutName = resolvedWorkoutName(record.fields, header: header)
        let rpe = CompetitorCSVValueParser.parseRPE(
            RFC4180CSVReader.column(record.fields, header, "rpe")
        ) ?? CompetitorCSVValueParser.rpeFromRIR(
            RFC4180CSVReader.column(record.fields, header, "rir")
        )
        let notes = RFC4180CSVReader.column(record.fields, header, "notes", "note")
        let setOrder = CompetitorCSVValueParser.parseOptionalInt(
            RFC4180CSVReader.column(record.fields, header, "set order", "set", "set_index")
        )
        let warmup = CompetitorCSVValueParser.parseBoolFlag(
            RFC4180CSVReader.column(record.fields, header, "iswarmup", "warmup", "is warmup")
        )

        return .row(
            ImportedSetRow(
                date: date,
                endTime: nil,
                workoutName: workoutName,
                exerciseName: exercise,
                weight: pounds,
                unit: unit,
                reps: reps,
                setType: warmup ? .warmup : .working,
                rpe: rpe,
                setOrder: setOrder,
                notes: notes,
                cardioMetrics: nil
            )
        )
    }

    private static func resolvedWorkoutName(_ row: [String], header: [String: Int]) -> String {
        let program = RFC4180CSVReader.column(row, header, "program")
        let workout = RFC4180CSVReader.column(row, header, "workout name", "workout")
        let week = RFC4180CSVReader.column(row, header, "week")
        let day = RFC4180CSVReader.column(row, header, "day")
        let suffix = [week, day].filter { !$0.isEmpty }.joined(separator: " ")
        if !program.isEmpty, !workout.isEmpty, program.caseInsensitiveCompare(workout) != .orderedSame {
            let base = "\(program) · \(workout)"
            return suffix.isEmpty ? base : "\(base) · \(suffix)"
        }
        if !workout.isEmpty {
            return suffix.isEmpty ? workout : "\(workout) · \(suffix)"
        }
        if !program.isEmpty {
            return suffix.isEmpty ? program : "\(program) · \(suffix)"
        }
        if !week.isEmpty || !day.isEmpty {
            return [week, day].filter { !$0.isEmpty }.joined(separator: " ")
        }
        return "Boostcamp Workout"
    }

    private static func resolvedUnit(
        _ row: [String],
        header: [String: Int],
        defaultUnit: WeightDisplayUnit
    ) -> WeightDisplayUnit {
        if header["weight (kg)"] != nil || header["weight(kg)"] != nil { return .kilograms }
        if header["weight (lbs)"] != nil || header["weight(lbs)"] != nil || header["weight (lb)"] != nil {
            return .pounds
        }
        return CompetitorCSVValueParser.parseWeightUnit(
            RFC4180CSVReader.column(row, header, "weight unit", "unit")
        ) ?? defaultUnit
    }

    private static func weightCell(_ row: [String], header: [String: Int]) -> String {
        RFC4180CSVReader.column(
            row,
            header,
            "weight (kg)",
            "weight(kg)",
            "weight (lbs)",
            "weight(lbs)",
            "weight (lb)",
            "weight"
        )
    }
}

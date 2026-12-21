//
//  FitbodCSVParser.swift
//  FitLog
//
//  Fitbod WorkoutExport.csv → normalized imported set rows.
//  Columns: Date, Exercise, Reps, Weight(kg)|Weight(lbs)|Weight, Duration(s),
//  Distance(m), Incline, Resistance, isWarmup, Note, multiplier.
//

import Foundation

enum FitbodCSVParser {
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
        let exercise = RFC4180CSVReader.column(record.fields, header, "exercise")
        let dateText = RFC4180CSVReader.column(record.fields, header, "date")
        guard !exercise.isEmpty else {
            return skip(record, "Missing exercise name.")
        }
        guard let date = CompetitorCSVDateParser.parse(dateText) else {
            return skip(record, "Unrecognized date \"\(dateText)\".")
        }

        let repsRaw = RFC4180CSVReader.column(record.fields, header, "reps")
        let duration = CompetitorCSVValueParser.parseOptionalDouble(
            RFC4180CSVReader.column(record.fields, header, "duration(s)", "duration (s)", "duration")
        ) ?? 0
        let distance = CompetitorCSVValueParser.parseOptionalDouble(
            RFC4180CSVReader.column(record.fields, header, "distance(m)", "distance (m)", "distance")
        ) ?? 0
        let incline = CompetitorCSVValueParser.parseOptionalDouble(
            RFC4180CSVReader.column(record.fields, header, "incline")
        )
        let resistance = CompetitorCSVValueParser.parseOptionalDouble(
            RFC4180CSVReader.column(record.fields, header, "resistance")
        )

        let isCardio = (CompetitorCSVValueParser.parseReps(repsRaw, allowZero: true) ?? 0) == 0
            && (duration > 0 || distance > 0)
        let reps: Int
        if isCardio {
            reps = 0
        } else if let parsed = CompetitorCSVValueParser.parseReps(repsRaw) {
            reps = parsed
        } else {
            return skip(record, "Missing or invalid reps.")
        }

        guard let load = weight(record.fields, header: header, defaultUnit: defaultUnit) else {
            return skip(record, "Non-numeric weight.")
        }

        let warmup = CompetitorCSVValueParser.parseBoolFlag(
            RFC4180CSVReader.column(record.fields, header, "iswarmup", "is warmup")
        )
        var notes = RFC4180CSVReader.column(record.fields, header, "note", "notes")
        if let multiplier = CompetitorCSVValueParser.parseOptionalDouble(
            RFC4180CSVReader.column(record.fields, header, "multiplier")
        ), multiplier > 1 {
            let tag = "multiplier \(trimmedNumber(multiplier))"
            notes = notes.isEmpty ? tag : "\(notes) · \(tag)"
        }
        if let resistance, resistance > 0 {
            let tag = "resistance \(trimmedNumber(resistance))"
            notes = notes.isEmpty ? tag : "\(notes) · \(tag)"
        }

        var cardio: CardioMetrics?
        // Only zero-rep duration/distance rows are cardio. A strength set can
        // still carry Duration(s) without becoming a cardio entry.
        if isCardio {
            cardio = CardioMetrics(
                durationSec: duration > 0 ? Int(duration.rounded()) : nil,
                distanceM: distance > 0 ? distance : nil,
                incline: incline,
                source: .manual
            )
        }

        let endTime: Date? = duration > 0 ? date.addingTimeInterval(duration) : nil
        return .row(
            ImportedSetRow(
                date: date,
                endTime: endTime,
                workoutName: "Fitbod Workout",
                exerciseName: exercise,
                weight: load.pounds,
                unit: load.unit,
                reps: reps,
                setType: warmup ? .warmup : (isCardio ? .steadyState : .working),
                rpe: nil,
                setOrder: nil,
                notes: notes,
                cardioMetrics: cardio
            )
        )
    }

    private static func weight(
        _ row: [String],
        header: [String: Int],
        defaultUnit: WeightDisplayUnit
    ) -> (pounds: Double, unit: WeightDisplayUnit)? {
        if RFC4180CSVReader.hasAnyHeader(header, "weight(kg)", "weight (kg)") {
            let cell = RFC4180CSVReader.column(row, header, "weight(kg)", "weight (kg)")
            guard let pounds = CompetitorCSVValueParser.storedPounds(from: cell, unit: .kilograms) else { return nil }
            return (pounds, .kilograms)
        }
        if RFC4180CSVReader.hasAnyHeader(header, "weight(lbs)", "weight (lbs)", "weight(lb)", "weight (lb)") {
            let cell = RFC4180CSVReader.column(row, header, "weight(lbs)", "weight (lbs)", "weight(lb)", "weight (lb)")
            guard let pounds = CompetitorCSVValueParser.storedPounds(from: cell, unit: .pounds) else { return nil }
            return (pounds, .pounds)
        }
        if header["weight"] != nil {
            let unit = CompetitorCSVValueParser.parseWeightUnit(
                RFC4180CSVReader.column(row, header, "weight unit", "unit")
            ) ?? defaultUnit
            let cell = RFC4180CSVReader.column(row, header, "weight")
            guard let pounds = CompetitorCSVValueParser.storedPounds(from: cell, unit: unit) else { return nil }
            return (pounds, unit)
        }
        return (0, defaultUnit)
    }

    private static func skip(_ record: RFC4180CSVReader.Record, _ message: String) -> RowParse {
        .skip(CSVImportWarning(rowNumber: record.rowNumber, message: message))
    }

    private static func trimmedNumber(_ value: Double) -> String {
        if value == value.rounded() { return String(Int(value)) }
        return String(format: "%.2f", value)
    }
}

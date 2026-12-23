//
//  WorkoutCSVExporter.swift
//  FitLog
//
//  Free-tier Hevy / Strong CSV export. Pure, deterministic, RFC 4180.
//  Column names match `ThirdPartyCSVImport` / `DataTransferService.detectCSVSource`.
//  User-controlled text is neutralized against spreadsheet formula injection.
//

import Foundation

enum WorkoutCSVExportFormat: String, CaseIterable, Codable, Sendable {
    case hevy
    case strong
}

struct WorkoutCSVExporter: Sendable {
    var calendar: Calendar
    var timeZone: TimeZone

    /// Hevy columns that carry user-controlled text.
    private static let hevyTextColumns: Set<Int> = [0, 3, 4, 6]
    /// Strong columns that carry user-controlled text.
    private static let strongTextColumns: Set<Int> = [1, 3, 9, 10]

    init(
        calendar: Calendar = {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
            return calendar
        }(),
        timeZone: TimeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
    ) {
        var calendar = calendar
        calendar.timeZone = timeZone
        self.calendar = calendar
        self.timeZone = timeZone
    }

    func export(
        sessions: [WorkoutSession],
        exerciseName: @escaping @Sendable (UUID) -> String?,
        displayUnit: WeightDisplayUnit,
        format: WorkoutCSVExportFormat
    ) -> String {
        export(
            payload: .make(
                sessions: sessions,
                exerciseName: exerciseName,
                displayUnit: displayUnit,
                format: format
            )
        )
    }

    func export(
        sessions: [WorkoutSession],
        exercisesById: [UUID: Exercise],
        displayUnit: WeightDisplayUnit,
        format: WorkoutCSVExportFormat
    ) -> String {
        export(
            sessions: sessions,
            exerciseName: { exercisesById[$0]?.name },
            displayUnit: displayUnit,
            format: format
        )
    }

    func export(payload: WorkoutCSVExportPayload) -> String {
        switch payload.format {
        case .hevy:
            return exportHevy(payload)
        case .strong:
            return exportStrong(payload)
        }
    }

    // MARK: - Hevy

    private func exportHevy(_ payload: WorkoutCSVExportPayload) -> String {
        let weightHeader = payload.displayUnit == .kilograms ? "weight_kg" : "weight_lbs"
        let header = [
            "title",
            "start_time",
            "end_time",
            "description",
            "exercise_title",
            "superset_id",
            "exercise_notes",
            "set_index",
            "set_type",
            weightHeader,
            "reps",
            "distance_km",
            "duration_seconds",
            "rpe",
        ]
        var rows: [[String]] = [header]
        for session in chronological(payload.sessions) {
            let start = formatTimestamp(session.startTime)
            let end = formatTimestamp(session.endTime ?? session.startTime)
            for log in session.logs {
                var setIndex = 1
                for set in log.sets {
                    if let reps = exportReps(for: set) {
                        rows.append([
                            session.workoutName,
                            start,
                            end,
                            session.sessionNotes,
                            log.exerciseName,
                            log.supersetId,
                            hevyNotes(log: log, set: set),
                            "\(setIndex)",
                            hevySetType(set),
                            formatWeight(set.weightPounds, unit: payload.displayUnit),
                            reps,
                            formatDistanceKm(set),
                            formatDurationSeconds(set),
                            formatRPE(set.rpe),
                        ])
                        setIndex += 1
                    }
                    for segment in set.dropSegments where segment.reps > 0 {
                        rows.append([
                            session.workoutName,
                            start,
                            end,
                            session.sessionNotes,
                            log.exerciseName,
                            log.supersetId,
                            log.notes,
                            "\(setIndex)",
                            "dropset",
                            formatWeight(segment.weightPounds, unit: payload.displayUnit),
                            "\(segment.reps)",
                            "",
                            "",
                            "",
                        ])
                        setIndex += 1
                    }
                }
            }
        }
        return encode(rows, textColumns: Self.hevyTextColumns)
    }

    // MARK: - Strong

    private func exportStrong(_ payload: WorkoutCSVExportPayload) -> String {
        let weightHeader = payload.displayUnit == .kilograms ? "Weight (kg)" : "Weight (lbs)"
        let header = [
            "Date",
            "Workout Name",
            "Duration (sec)",
            "Exercise Name",
            "Set Order",
            weightHeader,
            "Reps",
            "Distance",
            "Seconds",
            "Notes",
            "Workout Notes",
            "RPE",
            "Superset",
        ]
        var rows: [[String]] = [header]
        for session in chronological(payload.sessions) {
            let start = formatTimestamp(session.startTime)
            let duration = strongDurationSeconds(session)
            for log in session.logs {
                var workingOrder = 1
                for set in log.sets {
                    if let reps = exportReps(for: set) {
                        rows.append([
                            start,
                            session.workoutName,
                            duration,
                            log.exerciseName,
                            strongSetOrder(set, workingOrder: workingOrder),
                            formatWeight(set.weightPounds, unit: payload.displayUnit),
                            reps,
                            formatDistanceMeters(set),
                            formatDurationSeconds(set),
                            strongNotes(log: log, set: set),
                            session.sessionNotes,
                            formatRPE(set.rpe),
                            log.supersetId,
                        ])
                        if set.setType != .warmup && set.setType != .failure {
                            workingOrder += 1
                        }
                    }
                    for segment in set.dropSegments where segment.reps > 0 {
                        rows.append([
                            start,
                            session.workoutName,
                            duration,
                            log.exerciseName,
                            "D",
                            formatWeight(segment.weightPounds, unit: payload.displayUnit),
                            "\(segment.reps)",
                            "",
                            "",
                            log.notes,
                            session.sessionNotes,
                            "",
                            log.supersetId,
                        ])
                    }
                }
            }
        }
        return encode(rows, textColumns: Self.strongTextColumns)
    }

    // MARK: - Shared helpers

    /// RFC 4180 field quoting. Does not apply formula-injection neutralization.
    /// Newlines are detected via Unicode scalars because Swift treats `\r\n` as
    /// one `Character`, so `contains("\n")` / `contains("\r")` miss CRLF.
    static func escapeField(_ raw: String) -> String {
        let needsQuotes = raw.contains(",")
            || raw.contains("\"")
            || containsNewlineScalar(raw)
            || raw.first?.isWhitespace == true
            || raw.last?.isWhitespace == true
        guard needsQuotes else { return raw }
        return "\"\(raw.replacingOccurrences(of: "\"", with: "\"\""))\""
    }

    /// Neutralizes spreadsheet formula injection, then applies RFC 4180 quoting.
    static func escapeTextField(_ raw: String) -> String {
        escapeField(neutralizeSpreadsheetFormula(raw))
    }

    /// OWASP CSV-injection defense: prefix `'` when a text value would be treated
    /// as a formula. Checks the first character and the first non-whitespace
    /// character so leading spaces cannot bypass the filter. Numeric columns
    /// must not use this helper.
    static func neutralizeSpreadsheetFormula(_ raw: String) -> String {
        guard startsWithFormulaTrigger(raw) else { return raw }
        return "'" + raw
    }

    static func startsWithFormulaTrigger(_ raw: String) -> Bool {
        guard let first = raw.first else { return false }
        if isFormulaTrigger(first) { return true }
        let trimmed = raw.drop(while: { $0.isWhitespace })
        guard let visible = trimmed.first else { return false }
        return isFormulaTrigger(visible)
    }

    private static func isFormulaTrigger(_ character: Character) -> Bool {
        character == "="
            || character == "+"
            || character == "-"
            || character == "@"
            || character == "\t"
            || character == "\r"
            || character.isNewline
    }

    private static func containsNewlineScalar(_ raw: String) -> Bool {
        raw.unicodeScalars.contains { $0 == "\n" || $0 == "\r" }
    }

    private func encode(_ rows: [[String]], textColumns: Set<Int>) -> String {
        rows.enumerated().map { rowIndex, row in
            row.enumerated().map { columnIndex, value in
                if rowIndex > 0, textColumns.contains(columnIndex) {
                    return Self.escapeTextField(value)
                }
                return Self.escapeField(value)
            }.joined(separator: ",")
        }.joined(separator: "\n")
    }

    private func chronological(_ sessions: [WorkoutCSVSessionSnapshot]) -> [WorkoutCSVSessionSnapshot] {
        sessions.sorted { lhs, rhs in
            if lhs.startTime != rhs.startTime {
                return lhs.startTime < rhs.startTime
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    private func formatTimestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: date)
    }

    private func formatWeight(_ storedPounds: Double, unit: WeightDisplayUnit) -> String {
        let display = WeightStoreConversion.displayValue(storedPounds: storedPounds, unit: unit)
        return formatNumber(display)
    }

    private func formatNumber(_ value: Double) -> String {
        if !value.isFinite { return "0" }
        let rounded = (value * 1000).rounded() / 1000
        if abs(rounded - rounded.rounded()) < 0.000_000_1 {
            return String(Int(rounded.rounded()))
        }
        var text = String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), rounded)
        while text.contains("."), text.last == "0" {
            text.removeLast()
        }
        if text.last == "." { text.removeLast() }
        return text
    }

    private func formatRPE(_ rpe: Double?) -> String {
        guard let rpe else { return "" }
        return formatNumber(rpe)
    }

    /// Hevy / Strong keep their published headers. Unilateral L/R values are
    /// appended to the exercise notes so a spreadsheet still shows both sides.
    private func hevyNotes(log: WorkoutCSVLogSnapshot, set: WorkoutCSVSetSnapshot) -> String {
        notesWithUnilateral(base: log.notes, set: set)
    }

    private func strongNotes(log: WorkoutCSVLogSnapshot, set: WorkoutCSVSetSnapshot) -> String {
        notesWithUnilateral(base: log.notes, set: set)
    }

    private func notesWithUnilateral(base: String, set: WorkoutCSVSetSnapshot) -> String {
        guard let entry = set.unilateral else { return base }
        let side = UnilateralLogging.compactLabel(for: entry, unit: .pounds)
        let trimmed = base.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return side }
        return "\(trimmed) · \(side)"
    }

    private func hevySetType(_ set: WorkoutCSVSetSnapshot) -> String {
        switch set.setType {
        case .warmup: return "warmup"
        case .dropSet: return "dropset"
        case .failure: return "failure"
        case .working, .amrap, .timed, .intervalWork, .intervalRest, .steadyState:
            return "normal"
        }
    }

    private func strongSetOrder(_ set: WorkoutCSVSetSnapshot, workingOrder: Int) -> String {
        switch set.setType {
        case .warmup: return "W"
        case .failure: return "F"
        case .dropSet: return "D"
        case .working, .amrap, .timed, .intervalWork, .intervalRest, .steadyState:
            return "\(workingOrder)"
        }
    }

    /// `importThirdPartyCSV` skips rows whose reps are not positive. Timed holds already
    /// store duration in `reps`. Cardio rows with `reps == 0` export duration seconds as
    /// reps so the row survives reimport. Empty or distance-only rows with no positive
    /// duration are omitted rather than invented as 1-rep sets.
    private func exportReps(for set: WorkoutCSVSetSnapshot) -> String? {
        if set.reps > 0 { return "\(set.reps)" }
        if let seconds = set.durationSec, seconds > 0 {
            return "\(seconds)"
        }
        return nil
    }

    private func formatDurationSeconds(_ set: WorkoutCSVSetSnapshot) -> String {
        if let seconds = set.durationSec, seconds > 0 {
            return "\(seconds)"
        }
        if set.setType == .timed, set.reps > 0 {
            return "\(set.reps)"
        }
        return ""
    }

    private func formatDistanceKm(_ set: WorkoutCSVSetSnapshot) -> String {
        guard let meters = set.distanceM, meters > 0 else { return "" }
        return formatNumber(meters / 1000.0)
    }

    private func formatDistanceMeters(_ set: WorkoutCSVSetSnapshot) -> String {
        guard let meters = set.distanceM, meters > 0 else { return "" }
        return formatNumber(meters)
    }

    private func strongDurationSeconds(_ session: WorkoutCSVSessionSnapshot) -> String {
        let end = session.endTime ?? session.startTime
        let seconds = max(0, Int(end.timeIntervalSince(session.startTime).rounded()))
        return "\(seconds)"
    }
}

//
//  WorkoutCSVExporter.swift
//  FitLog
//
//  Free-tier Hevy / Strong CSV export. Pure, deterministic, RFC 4180.
//  Column names match `ThirdPartyCSVImport` / `DataTransferService.detectCSVSource`.
//

import Foundation

enum WorkoutCSVExportFormat: String, CaseIterable, Codable, Sendable {
    case hevy
    case strong
}

struct WorkoutCSVExporter: Sendable {
    var calendar: Calendar
    var timeZone: TimeZone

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
        switch format {
        case .hevy:
            return exportHevy(sessions: sessions, exerciseName: exerciseName, displayUnit: displayUnit)
        case .strong:
            return exportStrong(sessions: sessions, exerciseName: exerciseName, displayUnit: displayUnit)
        }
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

    // MARK: - Hevy

    private func exportHevy(
        sessions: [WorkoutSession],
        exerciseName: @escaping @Sendable (UUID) -> String?,
        displayUnit: WeightDisplayUnit
    ) -> String {
        let weightHeader = displayUnit == .kilograms ? "weight_kg" : "weight_lbs"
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
        for session in chronological(sessions) {
            let start = formatTimestamp(session.startTime)
            let end = formatTimestamp(session.endTime ?? session.startTime)
            for log in session.exerciseLogs {
                let name = resolvedName(for: log, lookup: exerciseName)
                let superset = log.supersetTag?.groupId.uuidString ?? ""
                var setIndex = 1
                for set in log.loggedSets {
                    if let reps = exportReps(for: set) {
                        rows.append([
                            session.workout.name,
                            start,
                            end,
                            session.sessionNotes,
                            name,
                            superset,
                            log.notes,
                            "\(setIndex)",
                            hevySetType(set),
                            formatWeight(set.weight, unit: displayUnit),
                            reps,
                            formatDistanceKm(set),
                            formatDurationSeconds(set),
                            formatRPE(set.rpe),
                        ])
                        setIndex += 1
                    }
                    for segment in set.dropSegments where segment.reps > 0 {
                        rows.append([
                            session.workout.name,
                            start,
                            end,
                            session.sessionNotes,
                            name,
                            superset,
                            log.notes,
                            "\(setIndex)",
                            "dropset",
                            formatWeight(segment.weight, unit: displayUnit),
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
        return encode(rows)
    }

    // MARK: - Strong

    private func exportStrong(
        sessions: [WorkoutSession],
        exerciseName: @escaping @Sendable (UUID) -> String?,
        displayUnit: WeightDisplayUnit
    ) -> String {
        let weightHeader = displayUnit == .kilograms ? "Weight (kg)" : "Weight (lbs)"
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
        for session in chronological(sessions) {
            let start = formatTimestamp(session.startTime)
            let duration = strongDurationSeconds(session)
            for log in session.exerciseLogs {
                let name = resolvedName(for: log, lookup: exerciseName)
                let superset = log.supersetTag?.groupId.uuidString ?? ""
                var workingOrder = 1
                for set in log.loggedSets {
                    if let reps = exportReps(for: set) {
                        rows.append([
                            start,
                            session.workout.name,
                            duration,
                            name,
                            strongSetOrder(set, workingOrder: workingOrder),
                            formatWeight(set.weight, unit: displayUnit),
                            reps,
                            formatDistanceMeters(set),
                            formatDurationSeconds(set),
                            log.notes,
                            session.sessionNotes,
                            formatRPE(set.rpe),
                            superset,
                        ])
                        if set.setType != .warmup && set.setType != .failure {
                            workingOrder += 1
                        }
                    }
                    for segment in set.dropSegments where segment.reps > 0 {
                        rows.append([
                            start,
                            session.workout.name,
                            duration,
                            name,
                            "D",
                            formatWeight(segment.weight, unit: displayUnit),
                            "\(segment.reps)",
                            "",
                            "",
                            log.notes,
                            session.sessionNotes,
                            "",
                            superset,
                        ])
                    }
                }
            }
        }
        return encode(rows)
    }

    // MARK: - Shared helpers

    static func escapeField(_ raw: String) -> String {
        let needsQuotes = raw.contains(",")
            || raw.contains("\"")
            || raw.contains("\n")
            || raw.contains("\r")
            || raw.first?.isWhitespace == true
            || raw.last?.isWhitespace == true
        guard needsQuotes else { return raw }
        return "\"\(raw.replacingOccurrences(of: "\"", with: "\"\""))\""
    }

    private func encode(_ rows: [[String]]) -> String {
        rows.map { row in
            row.map(Self.escapeField).joined(separator: ",")
        }.joined(separator: "\n")
    }

    private func chronological(_ sessions: [WorkoutSession]) -> [WorkoutSession] {
        sessions.sorted { lhs, rhs in
            if lhs.startTime != rhs.startTime {
                return lhs.startTime < rhs.startTime
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    private func resolvedName(
        for log: ExerciseLog,
        lookup: (UUID) -> String?
    ) -> String {
        if let id = log.workoutExercise.exerciseId, let name = lookup(id), !name.isEmpty {
            return name
        }
        if let snapshot = log.workoutExercise.snapshot?.nameAtTimeOfLog, !snapshot.isEmpty {
            return snapshot
        }
        let slot = log.workoutExercise.slotLabel
        return slot.isEmpty ? "Unknown Exercise" : slot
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

    private func hevySetType(_ set: LoggedSet) -> String {
        switch set.setType {
        case .warmup: return "warmup"
        case .dropSet: return "dropset"
        case .failure: return "failure"
        case .working, .amrap, .timed, .intervalWork, .intervalRest, .steadyState:
            return "normal"
        }
    }

    private func strongSetOrder(_ set: LoggedSet, workingOrder: Int) -> String {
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
    private func exportReps(for set: LoggedSet) -> String? {
        if set.reps > 0 { return "\(set.reps)" }
        if let seconds = set.cardioMetrics?.durationSec, seconds > 0 {
            return "\(seconds)"
        }
        return nil
    }

    private func formatDurationSeconds(_ set: LoggedSet) -> String {
        if let seconds = set.cardioMetrics?.durationSec, seconds > 0 {
            return "\(seconds)"
        }
        if set.setType == .timed, set.reps > 0 {
            return "\(set.reps)"
        }
        return ""
    }

    private func formatDistanceKm(_ set: LoggedSet) -> String {
        guard let meters = set.cardioMetrics?.distanceM, meters > 0 else { return "" }
        return formatNumber(meters / 1000.0)
    }

    private func formatDistanceMeters(_ set: LoggedSet) -> String {
        guard let meters = set.cardioMetrics?.distanceM, meters > 0 else { return "" }
        return formatNumber(meters)
    }

    private func strongDurationSeconds(_ session: WorkoutSession) -> String {
        let end = session.endTime ?? session.startTime
        let seconds = max(0, Int(end.timeIntervalSince(session.startTime).rounded()))
        return "\(seconds)"
    }
}

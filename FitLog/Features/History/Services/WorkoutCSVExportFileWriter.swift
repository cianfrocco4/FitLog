//
//  WorkoutCSVExportFileWriter.swift
//  FitLog
//
//  Free workout CSV export. Writes a temporary file for the system share sheet.
//  Never consults EntitlementStore or PremiumFeature.
//

import Foundation

enum WorkoutCSVExportResult: Equatable, Sendable {
    case empty
    case ready(URL)
}

enum WorkoutCSVExportFileWriter {
    static let emptyStateMessage =
        "No logged workouts yet. Finish a workout to export a CSV."

    static func filename(
        on date: Date = Date(),
        calendar: Calendar = .current
    ) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return "\(AppBrand.exportFilePrefix)-Workouts-\(formatter.string(from: date)).csv"
    }

    static func hasExportableWorkouts(_ sessions: [WorkoutSession]) -> Bool {
        sessions.contains { session in
            session.exerciseLogs.contains { log in
                log.loggedSets.contains { set in
                    set.reps > 0 || (set.cardioMetrics?.durationSec ?? 0) > 0
                }
            }
        }
    }

    static func exercisesById(from library: [Exercise]) -> [UUID: Exercise] {
        Dictionary(library.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// Writes Hevy or Strong CSV using the user's display unit. Free for every account.
    static func write(
        sessions: [WorkoutSession],
        exercises: [Exercise],
        displayUnit: WeightDisplayUnit,
        format: WorkoutCSVExportFormat,
        now: Date = Date(),
        calendar: Calendar = .current,
        exporter: WorkoutCSVExporter = WorkoutCSVExporter(),
        fileManager: FileManager = .default
    ) throws -> WorkoutCSVExportResult {
        guard hasExportableWorkouts(sessions) else { return .empty }

        let csv = exporter.export(
            sessions: sessions,
            exercisesById: exercisesById(from: exercises),
            displayUnit: displayUnit,
            format: format
        )
        // Unique folder keeps the share-sheet name Carbide-Workouts-YYYY-MM-DD.csv
        // while Hevy and Strong exports cannot overwrite each other.
        let directory = fileManager.temporaryDirectory
            .appendingPathComponent("CarbideCSVExport-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(filename(on: now, calendar: calendar))
        try csv.write(to: url, atomically: true, encoding: .utf8)
        return .ready(url)
    }
}

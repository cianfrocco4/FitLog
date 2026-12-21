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

    /// Dedicated folder so cleanup never walks unrelated temp files.
    static let exportDirectoryName = "CarbideCSVExports"

    /// Legacy per-export folders written before the dedicated directory existed.
    static let legacyExportDirectoryPrefix = "CarbideCSVExport-"

    /// Share-sheet filenames always start with this prefix.
    static let exportFilenamePrefix = "\(AppBrand.exportFilePrefix)-Workouts-"

    /// Previous export files older than this are treated as stale.
    static let staleExportAge: TimeInterval = 24 * 60 * 60

    static func filename(
        on date: Date = Date(),
        calendar: Calendar = .current
    ) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return "\(exportFilenamePrefix)\(formatter.string(from: date)).csv"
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

    static func exportRoot(
        in temporaryDirectory: URL = FileManager.default.temporaryDirectory
    ) -> URL {
        temporaryDirectory.appendingPathComponent(exportDirectoryName, isDirectory: true)
    }

    /// Snapshots history on the main actor, then serializes and writes off the main thread.
    @MainActor
    static func writeInBackground(
        sessions: [WorkoutSession],
        exercises: [Exercise],
        displayUnit: WeightDisplayUnit,
        format: WorkoutCSVExportFormat,
        now: Date = Date(),
        calendar: Calendar = .current,
        exporter: WorkoutCSVExporter = WorkoutCSVExporter(),
        temporaryDirectory: URL = FileManager.default.temporaryDirectory,
        staleAfter: TimeInterval = staleExportAge
    ) async throws -> WorkoutCSVExportResult {
        let payload = WorkoutCSVExportPayload.make(
            sessions: sessions,
            exercisesById: exercisesById(from: exercises),
            displayUnit: displayUnit,
            format: format
        )
        return try await Task.detached(priority: .userInitiated) {
            try write(
                payload: payload,
                now: now,
                calendar: calendar,
                exporter: exporter,
                fileManager: FileManager(),
                temporaryDirectory: temporaryDirectory,
                staleAfter: staleAfter
            )
        }.value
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
        fileManager: FileManager = .default,
        temporaryDirectory: URL? = nil,
        staleAfter: TimeInterval = staleExportAge
    ) throws -> WorkoutCSVExportResult {
        let payload = WorkoutCSVExportPayload.make(
            sessions: sessions,
            exercisesById: exercisesById(from: exercises),
            displayUnit: displayUnit,
            format: format
        )
        return try write(
            payload: payload,
            now: now,
            calendar: calendar,
            exporter: exporter,
            fileManager: fileManager,
            temporaryDirectory: temporaryDirectory ?? fileManager.temporaryDirectory,
            staleAfter: staleAfter
        )
    }

    static func write(
        payload: WorkoutCSVExportPayload,
        now: Date = Date(),
        calendar: Calendar = .current,
        exporter: WorkoutCSVExporter = WorkoutCSVExporter(),
        fileManager: FileManager = .default,
        temporaryDirectory: URL? = nil,
        staleAfter: TimeInterval = staleExportAge
    ) throws -> WorkoutCSVExportResult {
        let tempRoot = temporaryDirectory ?? fileManager.temporaryDirectory
        try cleanupStaleExports(
            in: tempRoot,
            fileManager: fileManager,
            now: now,
            staleAfter: staleAfter
        )

        guard payload.hasExportableWorkouts else { return .empty }

        let csv = exporter.export(payload: payload)
        // Unique folder keeps the share-sheet name Carbide-Workouts-YYYY-MM-DD.csv
        // while Hevy and Strong exports cannot overwrite each other.
        let directory = exportRoot(in: tempRoot)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(filename(on: now, calendar: calendar))
        try csv.write(to: url, atomically: true, encoding: .utf8)
        return .ready(url)
    }

    /// Removes stale Carbide workout CSV export artifacts only.
    /// Unrelated files in `temporaryDirectory` are left untouched.
    static func cleanupStaleExports(
        in temporaryDirectory: URL = FileManager.default.temporaryDirectory,
        fileManager: FileManager = .default,
        now: Date = Date(),
        staleAfter: TimeInterval = staleExportAge
    ) throws {
        try pruneDirectoryContents(
            of: exportRoot(in: temporaryDirectory),
            fileManager: fileManager,
            now: now,
            staleAfter: staleAfter,
            removeDirectoryIfEmpty: true
        )
        try pruneLegacyExportDirectories(
            in: temporaryDirectory,
            fileManager: fileManager,
            now: now,
            staleAfter: staleAfter
        )
    }

    static func isCarbideWorkoutCSVExport(url: URL) -> Bool {
        let name = url.lastPathComponent
        if name == exportDirectoryName { return true }
        if name.hasPrefix(legacyExportDirectoryPrefix) { return true }
        if name.hasPrefix(exportFilenamePrefix), name.hasSuffix(".csv") { return true }
        return url.pathComponents.contains(exportDirectoryName)
    }

    private static func pruneDirectoryContents(
        of directory: URL,
        fileManager: FileManager,
        now: Date,
        staleAfter: TimeInterval,
        removeDirectoryIfEmpty: Bool
    ) throws {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: directory.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            return
        }

        let children = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        for child in children {
            if isStale(child, fileManager: fileManager, now: now, staleAfter: staleAfter) {
                try fileManager.removeItem(at: child)
            }
        }

        if removeDirectoryIfEmpty {
            let remaining = try fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )
            if remaining.isEmpty {
                try fileManager.removeItem(at: directory)
            }
        }
    }

    private static func pruneLegacyExportDirectories(
        in temporaryDirectory: URL,
        fileManager: FileManager,
        now: Date,
        staleAfter: TimeInterval
    ) throws {
        let children = try fileManager.contentsOfDirectory(
            at: temporaryDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        for child in children {
            let name = child.lastPathComponent
            let isLegacyDirectory = name.hasPrefix(legacyExportDirectoryPrefix)
            let isLooseExportFile = name.hasPrefix(exportFilenamePrefix) && name.hasSuffix(".csv")
            guard isLegacyDirectory || isLooseExportFile else { continue }
            if isStale(child, fileManager: fileManager, now: now, staleAfter: staleAfter) {
                try fileManager.removeItem(at: child)
            }
        }
    }

    private static func isStale(
        _ url: URL,
        fileManager: FileManager,
        now: Date,
        staleAfter: TimeInterval
    ) -> Bool {
        let values = try? url.resourceValues(forKeys: [.contentModificationDateKey])
        let modified = values?.contentModificationDate ?? .distantPast
        return now.timeIntervalSince(modified) >= staleAfter
    }
}

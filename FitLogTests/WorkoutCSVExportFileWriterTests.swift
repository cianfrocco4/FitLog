//
//  WorkoutCSVExportFileWriterTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct WorkoutCSVExportFileWriterTests {
    @Test func filenameUsesCarbideWorkoutsDateStamp() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = 19
        let date = calendar.date(from: components) ?? Date()
        #expect(WorkoutCSVExportFileWriter.filename(on: date, calendar: calendar) == "Carbide-Workouts-2026-12-19.csv")
    }

    @Test func emptySessionsReturnEmptyWithoutWritingAShareFile() throws {
        let result = try WorkoutCSVExportFileWriter.write(
            sessions: [],
            exercises: [],
            displayUnit: .pounds,
            format: .hevy
        )
        #expect(result == .empty)
        #expect(WorkoutCSVExportFileWriter.hasExportableWorkouts([]) == false)
        #expect(WorkoutCSVExportFileWriter.emptyStateMessage.localizedCaseInsensitiveContains("No logged workouts"))
    }

    @Test func writesTemporaryCSVRespectingKilogramDisplayUnit() throws {
        let bench = Exercise(
            id: UUID(),
            name: "Barbell Bench Press",
            description: "",
            targetedMuscles: [.chest],
            exerciseRole: .compound
        )
        let stored = WeightStoreConversion.storedPounds(displayValue: 60, unit: .kilograms)
        let session = sampleSession(exercise: bench, weight: stored)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = 19
        let now = calendar.date(from: components) ?? Date()

        let result = try WorkoutCSVExportFileWriter.write(
            sessions: [session],
            exercises: [bench],
            displayUnit: .kilograms,
            format: .hevy,
            now: now,
            calendar: calendar
        )
        guard case .ready(let url) = result else {
            Issue.record("Expected a ready CSV URL")
            return
        }
        #expect(url.lastPathComponent == "Carbide-Workouts-2026-12-19.csv")
        #expect(url.path.contains(FileManager.default.temporaryDirectory.path) || url.path.contains("tmp"))
        let csv = try String(contentsOf: url, encoding: .utf8)
        #expect(csv.contains("weight_kg"))
        #expect(csv.contains("Barbell Bench Press"))
        #expect(csv.contains("60"))
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    @Test func freeExportWriterHasNoEntitlementGate() throws {
        // WorkoutCSVExportFileWriter.write takes sessions, library, unit, and format only.
        let bench = Exercise(
            id: UUID(),
            name: "Barbell Bench Press",
            description: "",
            targetedMuscles: [.chest]
        )
        let result = try WorkoutCSVExportFileWriter.write(
            sessions: [sampleSession(exercise: bench, weight: 135)],
            exercises: [bench],
            displayUnit: .pounds,
            format: .strong
        )
        guard case .ready(let url) = result else {
            Issue.record("Free CSV export should succeed without a premium check")
            return
        }
        let csv = try String(contentsOf: url, encoding: .utf8)
        #expect(csv.contains("Weight (lbs)"))
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    @Test func writeInBackgroundProducesTheSameCSVAsSynchronousWrite() async throws {
        let bench = Exercise(
            id: UUID(),
            name: "Barbell Bench Press",
            description: "",
            targetedMuscles: [.chest]
        )
        let session = sampleSession(exercise: bench, weight: 135)
        let temp = try makeIsolatedTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: temp) }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = 19
        let now = calendar.date(from: components) ?? Date()

        let sync = try WorkoutCSVExportFileWriter.write(
            sessions: [session],
            exercises: [bench],
            displayUnit: .pounds,
            format: .hevy,
            now: now,
            calendar: calendar,
            temporaryDirectory: temp
        )
        let background = try await WorkoutCSVExportFileWriter.writeInBackground(
            sessions: [session],
            exercises: [bench],
            displayUnit: .pounds,
            format: .hevy,
            now: now,
            calendar: calendar,
            temporaryDirectory: temp
        )
        guard case .ready(let syncURL) = sync, case .ready(let backgroundURL) = background else {
            Issue.record("Expected both writes to produce files")
            return
        }
        let syncCSV = try String(contentsOf: syncURL, encoding: .utf8)
        let backgroundCSV = try String(contentsOf: backgroundURL, encoding: .utf8)
        #expect(syncCSV == backgroundCSV)
        #expect(syncURL.path.contains(WorkoutCSVExportFileWriter.exportDirectoryName))
        #expect(backgroundURL.path.contains(WorkoutCSVExportFileWriter.exportDirectoryName))
    }

    @Test func emptyHistoryCleansStaleExportsAndWritesNothing() async throws {
        let temp = try makeIsolatedTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: temp) }
        let stale = try plantExportArtifact(
            in: temp,
            relativePath: "\(WorkoutCSVExportFileWriter.exportDirectoryName)/stale-id/Carbide-Workouts-2020-01-01.csv",
            contents: "stale",
            modified: Date(timeIntervalSince1970: 1)
        )
        let keep = temp.appendingPathComponent("unrelated-notes.txt")
        try "keep".write(to: keep, atomically: true, encoding: .utf8)

        let result = try await WorkoutCSVExportFileWriter.writeInBackground(
            sessions: [],
            exercises: [],
            displayUnit: .pounds,
            format: .hevy,
            now: Date(timeIntervalSince1970: 1_766_145_600),
            temporaryDirectory: temp,
            staleAfter: 60
        )
        #expect(result == .empty)
        #expect(FileManager.default.fileExists(atPath: stale.path) == false)
        #expect(FileManager.default.fileExists(atPath: keep.path))
        #expect(try String(contentsOf: keep, encoding: .utf8) == "keep")
    }

    @Test func cleanupRemovesOnlyStaleCarbideWorkoutCSVExports() throws {
        let temp = try makeIsolatedTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: temp) }
        let now = Date(timeIntervalSince1970: 1_766_145_600)
        let staleDate = now.addingTimeInterval(-120)

        let staleDedicated = try plantExportArtifact(
            in: temp,
            relativePath: "\(WorkoutCSVExportFileWriter.exportDirectoryName)/old-id/Carbide-Workouts-2020-01-01.csv",
            contents: "old-dedicated",
            modified: staleDate
        )
        let freshDedicated = try plantExportArtifact(
            in: temp,
            relativePath: "\(WorkoutCSVExportFileWriter.exportDirectoryName)/fresh-id/Carbide-Workouts-2026-12-19.csv",
            contents: "fresh-dedicated",
            modified: now
        )
        let staleLegacy = try plantExportArtifact(
            in: temp,
            relativePath: "\(WorkoutCSVExportFileWriter.legacyExportDirectoryPrefix)LEGACY/Carbide-Workouts-2020-01-01.csv",
            contents: "old-legacy",
            modified: staleDate
        )
        let keepNotes = temp.appendingPathComponent("user-notes.txt")
        try "do-not-touch".write(to: keepNotes, atomically: true, encoding: .utf8)
        let keepSessions = temp.appendingPathComponent("Carbide-Sessions-2026-12-19.csv")
        try "premium-sessions".write(to: keepSessions, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.modificationDate: staleDate], ofItemAtPath: keepNotes.path)
        try FileManager.default.setAttributes([.modificationDate: staleDate], ofItemAtPath: keepSessions.path)

        WorkoutCSVExportFileWriter.cleanupStaleExports(
            in: temp,
            now: now,
            staleAfter: 60
        )

        #expect(FileManager.default.fileExists(atPath: staleDedicated.path) == false)
        #expect(FileManager.default.fileExists(atPath: staleLegacy.deletingLastPathComponent().path) == false)
        #expect(FileManager.default.fileExists(atPath: freshDedicated.path))
        #expect(FileManager.default.fileExists(atPath: keepNotes.path))
        #expect(FileManager.default.fileExists(atPath: keepSessions.path))
        #expect(try String(contentsOf: keepNotes, encoding: .utf8) == "do-not-touch")
        #expect(try String(contentsOf: keepSessions, encoding: .utf8) == "premium-sessions")
        #expect(try String(contentsOf: freshDedicated, encoding: .utf8) == "fresh-dedicated")
        #expect(FileManager.default.fileExists(atPath: WorkoutCSVExportFileWriter.exportRoot(in: temp).path))
    }

    @Test func cleanupDoesNotThrowWhenStaleExportsAreAlreadyGone() throws {
        let temp = try makeIsolatedTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: temp) }
        let now = Date(timeIntervalSince1970: 1_766_145_600)
        let stale = try plantExportArtifact(
            in: temp,
            relativePath: "\(WorkoutCSVExportFileWriter.exportDirectoryName)/gone-id/Carbide-Workouts-2020-01-01.csv",
            contents: "stale",
            modified: now.addingTimeInterval(-120)
        )
        try FileManager.default.removeItem(at: stale.deletingLastPathComponent())

        WorkoutCSVExportFileWriter.cleanupStaleExports(
            in: temp,
            now: now,
            staleAfter: 60
        )
        WorkoutCSVExportFileWriter.cleanupStaleExports(
            in: temp,
            now: now,
            staleAfter: 60
        )
        #expect(FileManager.default.fileExists(atPath: stale.path) == false)
    }

    @Test func concurrentWritesKeepBothReadyCSVFiles() async throws {
        let bench = Exercise(
            id: UUID(),
            name: "Barbell Bench Press",
            description: "",
            targetedMuscles: [.chest]
        )
        let session = sampleSession(exercise: bench, weight: 135)
        let temp = try makeIsolatedTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: temp) }
        let stale = try plantExportArtifact(
            in: temp,
            relativePath: "\(WorkoutCSVExportFileWriter.exportDirectoryName)/stale-id/Carbide-Workouts-2020-01-01.csv",
            contents: "stale",
            modified: Date(timeIntervalSince1970: 1)
        )

        async let hevy = WorkoutCSVExportFileWriter.writeInBackground(
            sessions: [session],
            exercises: [bench],
            displayUnit: .pounds,
            format: .hevy,
            now: Date(timeIntervalSince1970: 1_766_145_600),
            temporaryDirectory: temp,
            staleAfter: 60
        )
        async let strong = WorkoutCSVExportFileWriter.writeInBackground(
            sessions: [session],
            exercises: [bench],
            displayUnit: .pounds,
            format: .strong,
            now: Date(timeIntervalSince1970: 1_766_145_600),
            temporaryDirectory: temp,
            staleAfter: 60
        )
        let results = try await [hevy, strong]
        for result in results {
            guard case .ready(let url) = result else {
                Issue.record("Concurrent export should still produce a CSV")
                return
            }
            #expect(FileManager.default.fileExists(atPath: url.path))
            let csv = try String(contentsOf: url, encoding: .utf8)
            #expect(csv.contains("Barbell Bench Press"))
        }
        #expect(FileManager.default.fileExists(atPath: stale.path) == false)
    }

    @Test func largeHistoryWriteProducesEveryExportableRow() throws {
        let bench = Exercise(
            id: UUID(),
            name: "Barbell Bench Press",
            description: "",
            targetedMuscles: [.chest]
        )
        let sessionCount = 400
        let extraSets = 25
        var sessions: [WorkoutSession] = []
        sessions.reserveCapacity(sessionCount)
        for _ in 0..<sessionCount {
            var session = sampleSession(exercise: bench, weight: 135)
            let start = session.startTime
            session.exerciseLogs[0].loggedSets.append(contentsOf: (0..<extraSets).map { offset in
                LoggedSet(
                    id: UUID(),
                    weight: 135,
                    reps: 8,
                    restTime: 90,
                    timestamp: start.addingTimeInterval(TimeInterval(offset)),
                    setType: .working
                )
            })
            sessions.append(session)
        }
        let totalSets = sessions.reduce(0) { $0 + $1.exerciseLogs[0].loggedSets.count }
        #expect(totalSets > 10_000)

        let temp = try makeIsolatedTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: temp) }
        let result = try WorkoutCSVExportFileWriter.write(
            sessions: sessions,
            exercises: [bench],
            displayUnit: .pounds,
            format: .strong,
            temporaryDirectory: temp
        )
        guard case .ready(let url) = result else {
            Issue.record("Expected a large-history CSV file")
            return
        }
        let csv = try String(contentsOf: url, encoding: .utf8)
        let lines = csv.split(separator: "\n", omittingEmptySubsequences: false)
        #expect(lines.count == totalSets + 1)
        #expect(csv.contains("Weight (lbs)"))
        #expect(csv.contains("Barbell Bench Press"))
    }

    @Test func hevyAndStrongExportsDoNotShareATemporaryPath() throws {
        let bench = Exercise(
            id: UUID(),
            name: "Barbell Bench Press",
            description: "",
            targetedMuscles: [.chest]
        )
        let session = sampleSession(exercise: bench, weight: 135)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = 19
        let now = calendar.date(from: components) ?? Date()

        let hevy = try WorkoutCSVExportFileWriter.write(
            sessions: [session],
            exercises: [bench],
            displayUnit: .pounds,
            format: .hevy,
            now: now,
            calendar: calendar
        )
        let strong = try WorkoutCSVExportFileWriter.write(
            sessions: [session],
            exercises: [bench],
            displayUnit: .pounds,
            format: .strong,
            now: now,
            calendar: calendar
        )
        guard case .ready(let hevyURL) = hevy, case .ready(let strongURL) = strong else {
            Issue.record("Expected both exports to write files")
            return
        }
        #expect(hevyURL != strongURL)
        #expect(hevyURL.lastPathComponent == "Carbide-Workouts-2026-12-19.csv")
        #expect(strongURL.lastPathComponent == "Carbide-Workouts-2026-12-19.csv")
        let hevyCSV = try String(contentsOf: hevyURL, encoding: .utf8)
        let strongCSV = try String(contentsOf: strongURL, encoding: .utf8)
        #expect(hevyCSV.contains("weight_lbs"))
        #expect(strongCSV.contains("Weight (lbs)"))
        try? FileManager.default.removeItem(at: hevyURL.deletingLastPathComponent())
        try? FileManager.default.removeItem(at: strongURL.deletingLastPathComponent())
    }

    private func makeIsolatedTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("csv-writer-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @discardableResult
    private func plantExportArtifact(
        in root: URL,
        relativePath: String,
        contents: String,
        modified: Date
    ) throws -> URL {
        let url = root.appendingPathComponent(relativePath)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try contents.write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes(
            [.modificationDate: modified],
            ofItemAtPath: url.path
        )
        try FileManager.default.setAttributes(
            [.modificationDate: modified],
            ofItemAtPath: url.deletingLastPathComponent().path
        )
        return url
    }

    private func sampleSession(exercise: Exercise, weight: Double) -> WorkoutSession {
        let start = Date(timeIntervalSince1970: 1_766_145_600)
        let workoutExercise = WorkoutExercise(id: UUID(), exercise: exercise)
        let set = LoggedSet(
            id: UUID(),
            weight: weight,
            reps: 8,
            restTime: 90,
            timestamp: start,
            setType: .working
        )
        let log = ExerciseLog(id: UUID(), workoutExercise: workoutExercise, loggedSets: [set])
        return WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push", exercises: [workoutExercise]),
            startTime: start,
            endTime: start.addingTimeInterval(2_400),
            exerciseLogs: [log]
        )
    }
}

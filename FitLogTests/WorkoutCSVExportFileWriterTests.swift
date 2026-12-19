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

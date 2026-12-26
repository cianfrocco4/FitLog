//
//  BYOAIAnalysisExporterTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct BYOAIAnalysisExporterTests {
    private let benchId = UUID(uuidString: "11111111-1111-1111-1111-111111111111") ?? UUID()
    private let squatId = UUID(uuidString: "22222222-2222-2222-2222-222222222222") ?? UUID()
    private let now = date(year: 2026, month: 12, day: 26, hour: 12)

    private var exporter: BYOAIAnalysisExporter {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        calendar.firstWeekday = 2
        return BYOAIAnalysisExporter(calendar: calendar, timeZone: TimeZone(secondsFromGMT: 0) ?? .gmt)
    }

    @Test func markdownIncludesSessionsExercisesSetsPRsWeeklyVolumeAndUnits() {
        let result = exporter.export(
            sessions: [sampleSession(daysAgo: 2, workoutName: "Push A", weight: 135, reps: 8, rpe: 8)],
            exercises: library(),
            displayUnit: .pounds,
            limitations: [],
            options: BYOAIAnalysisExportOptions(format: .markdown, window: .fourWeeks, includeActiveLimitations: false),
            now: now
        )

        #expect(result.isEmpty == false)
        #expect(result.sessionCount == 1)
        #expect(result.text.contains("# Carbide training export"))
        #expect(result.text.contains("Units: lb"))
        #expect(result.text.contains("Not medical advice"))
        #expect(result.text.contains("## Block summary"))
        #expect(result.text.contains("Sessions: 1"))
        #expect(result.text.contains("### Weekly volume"))
        #expect(result.text.contains("lb·rep"))
        #expect(result.text.contains("## Recent PRs / top sets"))
        #expect(result.text.contains("Export Bench: 135 lb × 8"))
        #expect(result.text.contains("### 2026-12-24 — Push A"))
        #expect(result.text.contains("Export Bench:"))
        #expect(result.text.contains("8 × 135 lb"))
        #expect(result.text.contains("@ RPE 8"))
        #expect(result.text.contains("(Warm-up)"))
        #expect(result.text.contains("Chest:"))
        #expect(!result.text.contains("Workout Log AI"))
        #expect(!result.text.contains("Active training limitations"))
    }

    @Test func jsonIsDecodableAndSchemaComplete() throws {
        let result = exporter.export(
            sessions: [sampleSession(daysAgo: 1, workoutName: "Push A", weight: 185, reps: 5, rpe: 9)],
            exercises: library(),
            displayUnit: .pounds,
            limitations: [sampleLimitation()],
            options: BYOAIAnalysisExportOptions(format: .json, window: .fourWeeks, includeActiveLimitations: false),
            now: now
        )

        let document = try exporter.decodeJSON(result.text)
        #expect(document.schemaVersion == 1)
        #expect(document.app == "Carbide")
        #expect(document.unit == "lb")
        #expect(document.timeframe.weeks == 4)
        #expect(document.disclaimer.localizedCaseInsensitiveContains("not medical advice"))
        #expect(document.summary.sessions == 1)
        #expect(document.summary.sets > 0)
        #expect(document.summary.volumeUnit == "lb·rep")
        #expect(!document.summary.weekly.isEmpty)
        #expect(document.personalRecords.contains { $0.exercise == "Export Bench" && $0.unit == "lb" && $0.weight == 185 })
        #expect(document.sessions.first?.name == "Push A")
        #expect(document.sessions.first?.exercises.first?.sets.contains { $0.weight == 185 && $0.reps == 5 && $0.rpe == 9 } == true)
        #expect(document.activeLimitations == nil)
        #expect(document.emptyState == nil)
        #expect(!result.text.contains("shoulder"))
    }

    @Test func poundAndKilogramFormattingStayFaithful() throws {
        let session = sampleSession(daysAgo: 1, workoutName: "Push A", weight: 135, reps: 8, rpe: nil)
        let pounds = exporter.export(
            sessions: [session],
            exercises: library(),
            displayUnit: .pounds,
            limitations: [],
            options: BYOAIAnalysisExportOptions(format: .markdown, window: .fourWeeks, includeActiveLimitations: false),
            now: now
        )
        #expect(pounds.text.contains("8 × 135 lb"))
        #expect(pounds.text.contains("Units: lb"))
        #expect(!pounds.text.contains(" kg"))

        let kilograms = exporter.export(
            sessions: [session],
            exercises: library(),
            displayUnit: .kilograms,
            limitations: [],
            options: BYOAIAnalysisExportOptions(format: .json, window: .fourWeeks, includeActiveLimitations: false),
            now: now
        )
        let document = try exporter.decodeJSON(kilograms.text)
        let expectedKg = WeightStoreConversion.displayValue(storedPounds: 135, unit: .kilograms)
        let roundedKg = (expectedKg * 100).rounded() / 100
        #expect(document.unit == "kg")
        #expect(document.summary.volumeUnit == "kg·rep")
        #expect(document.personalRecords.first?.unit == "kg")
        #expect(abs((document.personalRecords.first?.weight ?? 0) - roundedKg) < 0.001)
        #expect(document.sessions.first?.exercises.first?.sets.contains { abs($0.weight - roundedKg) < 0.001 && $0.unit == "kg" } == true)
        #expect(!kilograms.text.contains("\"lb\""))
    }

    @Test func activeLimitationsAreExcludedByDefaultAndIncludedWhenOptedIn() throws {
        let limitation = sampleLimitation()
        let omitted = exporter.export(
            sessions: [sampleSession(daysAgo: 1, workoutName: "Push A", weight: 135, reps: 8, rpe: 8)],
            exercises: library(),
            displayUnit: .pounds,
            limitations: [limitation],
            options: .default,
            now: now
        )
        #expect(!omitted.text.contains("Active training limitations"))
        #expect(!omitted.text.localizedCaseInsensitiveContains("shoulder"))
        #expect(!omitted.text.contains("keep pressing conservative"))

        let markdown = exporter.export(
            sessions: [sampleSession(daysAgo: 1, workoutName: "Push A", weight: 135, reps: 8, rpe: 8)],
            exercises: library(),
            displayUnit: .pounds,
            limitations: [limitation],
            options: BYOAIAnalysisExportOptions(format: .markdown, window: .fourWeeks, includeActiveLimitations: true),
            now: now
        )
        #expect(markdown.text.contains("## Active training limitations"))
        #expect(markdown.text.contains("General fitness preferences — not medical advice."))
        #expect(markdown.text.contains("Shoulder: modify/cap load"))
        #expect(markdown.text.contains("keep pressing conservative"))

        let json = exporter.export(
            sessions: [sampleSession(daysAgo: 1, workoutName: "Push A", weight: 135, reps: 8, rpe: 8)],
            exercises: library(),
            displayUnit: .pounds,
            limitations: [limitation],
            options: BYOAIAnalysisExportOptions(format: .json, window: .fourWeeks, includeActiveLimitations: true),
            now: now
        )
        let document = try exporter.decodeJSON(json.text)
        #expect(document.activeLimitations?.count == 1)
        #expect(document.activeLimitations?.first?.region == "Shoulder")
        #expect(document.activeLimitations?.first?.mode == "modify/cap load")
    }

    @Test func lookbackWindowsFilterSessionsAndStayCompactForEightWeeks() {
        let recent = sampleSession(daysAgo: 10, workoutName: "Recent", weight: 135, reps: 8, rpe: 8)
        let older = sampleSession(daysAgo: 40, workoutName: "Older", weight: 155, reps: 5, rpe: 8)
        let stale = sampleSession(daysAgo: 90, workoutName: "Stale", weight: 95, reps: 10, rpe: 7)

        let four = exporter.export(
            sessions: [recent, older, stale],
            exercises: library(),
            displayUnit: .pounds,
            limitations: [],
            options: BYOAIAnalysisExportOptions(format: .markdown, window: .fourWeeks, includeActiveLimitations: false),
            now: now
        )
        #expect(four.sessionCount == 1)
        #expect(four.text.contains("Recent"))
        #expect(!four.text.contains("Older"))
        #expect(!four.text.contains("Stale"))

        let eight = exporter.export(
            sessions: [recent, older, stale],
            exercises: library(),
            displayUnit: .pounds,
            limitations: [],
            options: BYOAIAnalysisExportOptions(format: .markdown, window: .eightWeeks, includeActiveLimitations: false),
            now: now
        )
        #expect(eight.sessionCount == 2)
        #expect(eight.text.contains("Older"))
        #expect(!eight.text.contains("Stale"))

        let realistic = realisticEightWeekHistory()
        let compact = exporter.export(
            sessions: realistic,
            exercises: library(),
            displayUnit: .pounds,
            limitations: [],
            options: BYOAIAnalysisExportOptions(format: .markdown, window: .eightWeeks, includeActiveLimitations: false),
            now: now
        )
        #expect(compact.sessionCount == 32)
        #expect(compact.characterCount < 80_000)
        #expect(compact.characterCount > 1_000)
    }

    @Test func emptyHistoryProducesValidMarkdownAndJSON() throws {
        let markdown = exporter.export(
            sessions: [],
            exercises: library(),
            displayUnit: .pounds,
            limitations: [],
            options: BYOAIAnalysisExportOptions(format: .markdown, window: .fourWeeks, includeActiveLimitations: false),
            now: now
        )
        #expect(markdown.isEmpty)
        #expect(markdown.sessionCount == 0)
        #expect(markdown.text.contains("No completed workouts in the last 4 weeks"))
        #expect(markdown.text.contains("Sessions: 0"))
        #expect(markdown.text.contains("# Carbide training export"))

        let json = exporter.export(
            sessions: [],
            exercises: [],
            displayUnit: .kilograms,
            limitations: [],
            options: BYOAIAnalysisExportOptions(format: .json, window: .eightWeeks, includeActiveLimitations: false),
            now: now
        )
        let document = try exporter.decodeJSON(json.text)
        #expect(json.isEmpty)
        #expect(document.unit == "kg")
        #expect(document.timeframe.weeks == 8)
        #expect(document.summary.sessions == 0)
        #expect(document.sessions.isEmpty)
        #expect(document.personalRecords.isEmpty)
        #expect(document.emptyState?.contains("No completed workouts in the last 8 weeks") == true)
        #expect(document.activeLimitations == nil)
    }

    @Test func dropSetSegmentsAppearInMarkdownAndJSON() throws {
        var session = sampleSession(daysAgo: 1, workoutName: "Push A", weight: 185, reps: 6, rpe: 9)
        session.exerciseLogs[0].loggedSets[1].setType = .dropSet
        session.exerciseLogs[0].loggedSets[1].dropSegments = [
            DropSetSegment(weight: 155, reps: 6),
            DropSetSegment(weight: 135, reps: 8),
        ]

        let markdown = exporter.export(
            sessions: [session],
            exercises: library(),
            displayUnit: .pounds,
            limitations: [],
            options: BYOAIAnalysisExportOptions(format: .markdown, window: .fourWeeks, includeActiveLimitations: false),
            now: now
        )
        #expect(markdown.text.contains("6 × 185 lb → 6 × 155 lb → 8 × 135 lb (Drop set)"))
        #expect(markdown.text.contains("lb·rep"))

        let json = exporter.export(
            sessions: [session],
            exercises: library(),
            displayUnit: .kilograms,
            limitations: [],
            options: BYOAIAnalysisExportOptions(format: .json, window: .fourWeeks, includeActiveLimitations: false),
            now: now
        )
        let document = try exporter.decodeJSON(json.text)
        let dropSet = document.sessions.first?.exercises.first?.sets.first { $0.setType == "Drop set" }
        #expect(dropSet?.drops?.count == 2)
        let expectedFirstDrop = (WeightStoreConversion.displayValue(storedPounds: 155, unit: .kilograms) * 100).rounded() / 100
        #expect(abs((dropSet?.drops?.first?.weight ?? 0) - expectedFirstDrop) < 0.001)
        #expect(dropSet?.drops?.first?.reps == 6)
        #expect(dropSet?.drops?.last?.reps == 8)
        #expect(dropSet?.drops?.allSatisfy { $0.unit == "kg" } == true)
    }

    @Test func presentationCopyUsesCarbideAndDefaultWindow() {
        #expect(BYOAIAnalysisExportPresentation.rowTitle == "AI Analysis Export")
        #expect(BYOAIAnalysisExportPresentation.copyTitle == "Copy for AI")
        #expect(BYOAIAnalysisExportOptions.default.format == .markdown)
        #expect(BYOAIAnalysisExportOptions.default.window == .fourWeeks)
        #expect(BYOAIAnalysisExportOptions.default.includeActiveLimitations == false)
        #expect(!BYOAIAnalysisExportPresentation.rowDetail.contains("Workout Log AI"))
        #expect(BYOAIAnalysisExportPresentation.estimateLabel(sessionCount: 2, characterCount: 1200).contains("2 sessions"))
        #expect(BYOAIAnalysisLookbackWindow.fourWeeks.pickerTitle == "4 Weeks")
        #expect(BYOAIAnalysisExportFormat.json.pickerTitle == "JSON")
    }

    // MARK: - Fixtures

    private func library() -> [Exercise] {
        [
            Exercise(id: benchId, name: "Export Bench", description: "", targetedMuscles: [.chest]),
            Exercise(id: squatId, name: "Export Squat", description: "", targetedMuscles: [.quads]),
        ]
    }

    private func sampleLimitation() -> TrainingLimitation {
        TrainingLimitation(
            region: .shoulder,
            mode: .modifyCapLoad,
            note: "keep pressing conservative",
            status: .active
        )
    }

    private func sampleSession(
        daysAgo: Int,
        workoutName: String,
        weight: Double,
        reps: Int,
        rpe: Double?
    ) -> WorkoutSession {
        let start = calendarDate(daysAgo: daysAgo)
        let exercise = Exercise(id: benchId, name: "Export Bench", description: "", targetedMuscles: [.chest])
        let workoutExercise = WorkoutExercise(id: UUID(), exercise: exercise)
        let sets = [
            LoggedSet(id: UUID(), weight: 95, reps: 10, restTime: 60, timestamp: start, setType: .warmup),
            LoggedSet(id: UUID(), weight: weight, reps: reps, restTime: 90, timestamp: start, setType: .working, rpe: rpe),
            LoggedSet(id: UUID(), weight: weight, reps: reps, restTime: 90, timestamp: start, setType: .working, rpe: rpe),
        ]
        return WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: workoutName, exercises: [workoutExercise]),
            startTime: start,
            endTime: start.addingTimeInterval(2_700),
            exerciseLogs: [
                ExerciseLog(id: UUID(), workoutExercise: workoutExercise, loggedSets: sets)
            ]
        )
    }

    private func realisticEightWeekHistory() -> [WorkoutSession] {
        var sessions: [WorkoutSession] = []
        for week in 0..<8 {
            for day in [1, 2, 4, 5] {
                let daysAgo = (week * 7) + (6 - day)
                sessions.append(realisticSession(daysAgo: daysAgo, workoutName: week.isMultiple(of: 2) ? "Push" : "Pull"))
            }
        }
        return sessions
    }

    private func realisticSession(daysAgo: Int, workoutName: String) -> WorkoutSession {
        let start = calendarDate(daysAgo: daysAgo)
        let bench = WorkoutExercise(
            id: UUID(),
            exercise: Exercise(id: benchId, name: "Export Bench", description: "", targetedMuscles: [.chest])
        )
        let squat = WorkoutExercise(
            id: UUID(),
            exercise: Exercise(id: squatId, name: "Export Squat", description: "", targetedMuscles: [.quads])
        )
        func sets(weight: Double) -> [LoggedSet] {
            (0..<4).map { index in
                LoggedSet(
                    id: UUID(),
                    weight: weight,
                    reps: 8,
                    restTime: 90,
                    timestamp: start.addingTimeInterval(TimeInterval(index * 90)),
                    setType: .working,
                    rpe: 8
                )
            }
        }
        return WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: workoutName, exercises: [bench, squat]),
            startTime: start,
            endTime: start.addingTimeInterval(3_600),
            exerciseLogs: [
                ExerciseLog(id: UUID(), workoutExercise: bench, loggedSets: sets(weight: 135)),
                ExerciseLog(id: UUID(), workoutExercise: squat, loggedSets: sets(weight: 225)),
            ]
        )
    }

    private func calendarDate(daysAgo: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now
    }

    private static func date(year: Int, month: Int, day: Int, hour: Int) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return calendar.date(from: components) ?? Date(timeIntervalSince1970: 1_798_286_400)
    }
}

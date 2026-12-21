//
//  WorkoutCSVExporterTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct WorkoutCSVExporterTests {
    private let exporter = WorkoutCSVExporter()
    private let benchId = UUID(uuidString: "11111111-1111-1111-1111-111111111111") ?? UUID()
    private let curlId = UUID(uuidString: "22222222-2222-2222-2222-222222222222") ?? UUID()

    @Test func hevyAndStrongHeadersAndRows() {
        let sessions = [sampleSession()]
        let names = exerciseNames()

        let hevy = exporter.export(
            sessions: sessions,
            exerciseName: names,
            displayUnit: .pounds,
            format: .hevy
        )
        let hevyLines = hevy.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        #expect(hevyLines[0] == "title,start_time,end_time,description,exercise_title,superset_id,exercise_notes,set_index,set_type,weight_lbs,reps,distance_km,duration_seconds,rpe")
        #expect(hevyLines.count == 5)
        #expect(hevyLines[1].contains("warmup"))
        #expect(hevyLines[2].contains("normal"))
        #expect(DataTransferService.detectCSVSource(in: Data(hevy.utf8)) == .hevy)

        let strong = exporter.export(
            sessions: sessions,
            exerciseName: names,
            displayUnit: .pounds,
            format: .strong
        )
        let strongLines = strong.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        #expect(strongLines[0] == "Date,Workout Name,Duration (sec),Exercise Name,Set Order,Weight (lbs),Reps,Distance,Seconds,Notes,Workout Notes,RPE,Superset")
        #expect(strongLines[1].contains(",W,"))
        #expect(DataTransferService.detectCSVSource(in: Data(strong.utf8)) == .strong)
    }

    @Test func csvEscapesCommasQuotesAndNewlines() {
        var session = sampleSession()
        session.workout.name = "Push, \"A\""
        session.sessionNotes = "Felt strong\nand steady"
        session.exerciseLogs[0].notes = " Pause, 2s "
        session.exerciseLogs[0].workoutExercise = WorkoutExercise(
            id: session.exerciseLogs[0].workoutExercise.id,
            exercise: Exercise(
                id: benchId,
                name: "Bench, Press \"Wide\"",
                description: "",
                targetedMuscles: [.chest]
            )
        )

        let csv = exporter.export(
            sessions: [session],
            exerciseName: { _ in "Bench, Press \"Wide\"" },
            displayUnit: .pounds,
            format: .hevy
        )
        #expect(csv.contains("\"Push, \"\"A\"\"\""))
        #expect(csv.contains("\"Felt strong\nand steady\""))
        #expect(csv.contains("\"Bench, Press \"\"Wide\"\"\""))
        #expect(csv.contains("\" Pause, 2s \""))
        #expect(csv.contains("\r") == false)

        let parsed = DataTransferService.csvTable(from: Data(csv.utf8))
        #expect(parsed?.rows.count == 5)
        #expect(parsed?.rows[1][0] == "Push, \"A\"")
        #expect(parsed?.rows[1][3] == "Felt strong\nand steady")
        #expect(parsed?.rows[1][4] == "Bench, Press \"Wide\"")
    }

    @Test func poundAndKilogramConversion() {
        let session = sampleSession()
        let names = exerciseNames()
        let pounds = exporter.export(
            sessions: [session],
            exerciseName: names,
            displayUnit: .pounds,
            format: .hevy
        )
        #expect(pounds.contains("weight_lbs"))
        #expect(pounds.contains(",135,8,"))

        let kgSession = sampleSession(workingWeightLb: WeightStoreConversion.storedPounds(displayValue: 100, unit: .kilograms))
        let kg = exporter.export(
            sessions: [kgSession],
            exerciseName: names,
            displayUnit: .kilograms,
            format: .hevy
        )
        #expect(kg.contains("weight_kg"))
        #expect(kg.contains(",100,8,"))

        let strongKg = exporter.export(
            sessions: [kgSession],
            exerciseName: names,
            displayUnit: .kilograms,
            format: .strong
        )
        #expect(strongKg.contains("Weight (kg)"))
        #expect(strongKg.contains(",100,8,"))
    }

    @Test func setTypesAndSupersetTags() {
        let group = UUID(uuidString: "33333333-3333-3333-3333-333333333333") ?? UUID()
        var session = sampleSession()
        session.exerciseLogs[0].supersetTag = ExerciseSupersetTag(groupId: group, orderInGroup: 0)
        session.exerciseLogs[0].loggedSets.append(
            LoggedSet(
                id: UUID(),
                weight: 155,
                reps: 4,
                restTime: 90,
                timestamp: session.startTime,
                setType: .failure,
                rpe: 10
            )
        )
        session.exerciseLogs[0].loggedSets.append(
            LoggedSet(
                id: UUID(),
                weight: 115,
                reps: 8,
                restTime: 90,
                timestamp: session.startTime,
                setType: .dropSet,
                dropSegments: [DropSetSegment(weight: 95, reps: 8)],
                rpe: 9
            )
        )

        let hevy = exporter.export(
            sessions: [session],
            exerciseName: exerciseNames(),
            displayUnit: .pounds,
            format: .hevy
        )
        #expect(hevy.contains("warmup"))
        #expect(hevy.contains("normal"))
        #expect(hevy.contains("failure"))
        #expect(hevy.contains("dropset"))
        #expect(hevy.contains(group.uuidString))

        let strong = exporter.export(
            sessions: [session],
            exerciseName: exerciseNames(),
            displayUnit: .pounds,
            format: .strong
        )
        #expect(strong.contains(",W,"))
        #expect(strong.contains(",F,"))
        #expect(strong.contains(",D,"))
        #expect(strong.contains(group.uuidString))
    }

    @Test func emptyHistoryReturnsHeaderOnly() {
        let hevy = exporter.export(
            sessions: [],
            exerciseName: { _ in nil },
            displayUnit: .pounds,
            format: .hevy
        )
        #expect(hevy.split(separator: "\n").count == 1)
        #expect(hevy.hasPrefix("title,start_time,end_time"))

        let strong = exporter.export(
            sessions: [],
            exerciseName: { _ in nil },
            displayUnit: .kilograms,
            format: .strong
        )
        #expect(strong.split(separator: "\n").count == 1)
        #expect(strong.contains("Weight (kg)"))
    }

    @Test func chronologicalOrderingIsStable() {
        let later = sampleSession(startHour: 18, workoutName: "Later")
        let earlier = sampleSession(startHour: 7, workoutName: "Earlier")
        let csv = exporter.export(
            sessions: [later, earlier],
            exerciseName: exerciseNames(),
            displayUnit: .pounds,
            format: .hevy
        )
        let lines = csv.split(separator: "\n").map(String.init)
        // Each fixture session writes 4 set rows (1 warm-up + 3 working).
        #expect(lines.count == 9)
        #expect(lines[1].hasPrefix("Earlier,"))
        #expect(lines[4].hasPrefix("Earlier,"))
        #expect(lines[5].hasPrefix("Later,"))
        #expect(lines[8].hasPrefix("Later,"))
    }

    @Test func equalStartTimesBreakTiesBySessionId() {
        let earlierId = UUID(uuidString: "00000000-0000-0000-0000-0000000000AA") ?? UUID()
        let laterId = UUID(uuidString: "FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFAA") ?? UUID()
        var first = sampleSession(startHour: 9, workoutName: "Alpha")
        var second = sampleSession(startHour: 9, workoutName: "Zulu")
        first = WorkoutSession(
            id: laterId,
            workout: first.workout,
            startTime: first.startTime,
            endTime: first.endTime,
            exerciseLogs: first.exerciseLogs,
            sessionNotes: first.sessionNotes
        )
        second = WorkoutSession(
            id: earlierId,
            workout: second.workout,
            startTime: first.startTime,
            endTime: first.endTime,
            exerciseLogs: second.exerciseLogs,
            sessionNotes: second.sessionNotes
        )
        let csv = exporter.export(
            sessions: [first, second],
            exerciseName: exerciseNames(),
            displayUnit: .pounds,
            format: .hevy
        )
        let lines = csv.split(separator: "\n").map(String.init)
        #expect(lines[1].hasPrefix("Zulu,"))
        #expect(lines[5].hasPrefix("Alpha,"))

        let reversed = exporter.export(
            sessions: [second, first],
            exerciseName: exerciseNames(),
            displayUnit: .pounds,
            format: .hevy
        )
        #expect(csv == reversed)
    }

    @Test func posixDecimalsAndZeroRepCardioSurviveReimport() throws {
        let kgWeight = WeightStoreConversion.storedPounds(displayValue: 62.5, unit: .kilograms)
        var session = sampleSession(workingWeightLb: kgWeight)
        let run = Exercise(
            id: curlId,
            name: "CSV Export Run",
            description: "",
            targetedMuscles: [.quads],
            isCustom: true,
            modality: .cardio
        )
        let runExercise = WorkoutExercise(id: UUID(), exercise: run)
        session.workout.exercises.append(runExercise)
        session.exerciseLogs.append(
            ExerciseLog(
                id: UUID(),
                workoutExercise: runExercise,
                loggedSets: [
                    LoggedSet(
                        id: UUID(),
                        weight: 0,
                        reps: 0,
                        restTime: 0,
                        timestamp: session.startTime,
                        setType: .steadyState,
                        cardioMetrics: CardioMetrics(durationSec: 600, distanceM: 2000)
                    )
                ]
            )
        )

        let benchId = self.benchId
        let runId = self.curlId
        let hevy = exporter.export(
            sessions: [session],
            exerciseName: { id in
                if id == benchId { return "CSV Export Bench" }
                if id == runId { return "CSV Export Run" }
                return nil
            },
            displayUnit: .kilograms,
            format: .hevy
        )
        #expect(hevy.contains("62.5"))
        #expect(hevy.contains("62,5") == false)
        #expect(hevy.contains(",600,"))

        let library = [
            Exercise(id: benchId, name: "CSV Export Bench", description: "", targetedMuscles: [.chest], isCustom: true),
            Exercise(id: curlId, name: "CSV Export Run", description: "", targetedMuscles: [.quads], isCustom: true),
        ]
        let summary = try DataTransferService.importThirdPartyCSV(
            Data(hevy.utf8),
            library: library
        )
        #expect(summary.skippedRows == 0)
        #expect(summary.sessions.count == 1)
        let importedSets = summary.sessions[0].exerciseLogs.flatMap(\.loggedSets)
        #expect(importedSets.contains { $0.reps == 600 })
    }

    @Test func zeroRepEmptyAndDistanceOnlyRowsAreOmitted() throws {
        var session = sampleSession()
        session.exerciseLogs[0].loggedSets.append(
            LoggedSet(
                id: UUID(),
                weight: 135,
                reps: 0,
                restTime: 90,
                timestamp: session.startTime,
                setType: .working
            )
        )
        let run = Exercise(
            id: curlId,
            name: "CSV Export Run",
            description: "",
            targetedMuscles: [.quads],
            isCustom: true,
            modality: .cardio
        )
        let runExercise = WorkoutExercise(id: UUID(), exercise: run)
        session.workout.exercises.append(runExercise)
        session.exerciseLogs.append(
            ExerciseLog(
                id: UUID(),
                workoutExercise: runExercise,
                loggedSets: [
                    LoggedSet(
                        id: UUID(),
                        weight: 0,
                        reps: 0,
                        restTime: 0,
                        timestamp: session.startTime,
                        setType: .steadyState,
                        cardioMetrics: CardioMetrics(distanceM: 2000)
                    )
                ]
            )
        )

        let hevy = exporter.export(
            sessions: [session],
            exerciseName: exerciseNames(),
            displayUnit: .pounds,
            format: .hevy
        )
        let lines = hevy.split(separator: "\n").map(String.init)
        #expect(lines.count == 5)
        #expect(hevy.contains("CSV Export Curl") == false)
        #expect(hevy.contains("CSV Export Run") == false)

        let summary = try DataTransferService.importThirdPartyCSV(
            Data(hevy.utf8),
            library: [
                Exercise(id: benchId, name: "CSV Export Bench", description: "", targetedMuscles: [.chest], isCustom: true)
            ]
        )
        #expect(summary.skippedRows == 0)
        #expect(summary.sessions[0].exerciseLogs.flatMap(\.loggedSets).contains { $0.reps == 1 } == false)
    }

    @Test func roundTripThroughThirdPartyImporter() throws {
        let library = [
            Exercise(
                id: benchId,
                name: "CSV Export Bench",
                description: "",
                targetedMuscles: [.chest],
                isCustom: true,
                exerciseRole: .compound
            )
        ]
        let session = sampleSession()
        let hevy = exporter.export(
            sessions: [session],
            exerciseName: exerciseNames(),
            displayUnit: .pounds,
            format: .hevy
        )
        let hevySummary = try DataTransferService.importThirdPartyCSV(
            Data(hevy.utf8),
            library: library
        )
        #expect(hevySummary.sessions.count == 1)
        #expect(hevySummary.skippedRows == 0)
        let hevySets = hevySummary.sessions[0].exerciseLogs.flatMap(\.loggedSets)
        #expect(hevySets.contains { $0.setType == .warmup && $0.weight == 95 && $0.reps == 10 })
        #expect(hevySets.filter { $0.setType == .working && $0.weight == 135 && $0.reps == 8 }.count == 3)

        let kgWeight = WeightStoreConversion.storedPounds(displayValue: 60, unit: .kilograms)
        let kgSession = sampleSession(workingWeightLb: kgWeight)
        let strong = exporter.export(
            sessions: [kgSession],
            exerciseName: exerciseNames(),
            displayUnit: .kilograms,
            format: .strong
        )
        let strongSummary = try DataTransferService.importThirdPartyCSV(
            Data(strong.utf8),
            library: library,
            strongPlainWeightUnit: .pounds
        )
        #expect(strongSummary.sessions.count == 1)
        let strongWorking = strongSummary.sessions[0].exerciseLogs.flatMap(\.loggedSets).filter { $0.setType == .working }
        #expect(strongWorking.count == 3)
        for set in strongWorking {
            #expect(abs(set.weight - kgWeight) < 0.05)
            #expect(set.reps == 8)
        }
    }

    @Test func exportIsDeterministic() {
        let sessions = [sampleSession()]
        let first = exporter.export(
            sessions: sessions,
            exerciseName: exerciseNames(),
            displayUnit: .pounds,
            format: .hevy
        )
        let second = exporter.export(
            sessions: sessions,
            exerciseName: exerciseNames(),
            displayUnit: .pounds,
            format: .hevy
        )
        #expect(first == second)
        #expect(first.contains("\r") == false)
    }

    @Test func formulaInjectionIsNeutralizedOnTextColumnsOnly() {
        var session = sampleSession()
        session.workout.name = "=SUM(A1)"
        session.sessionNotes = "+cmd"
        session.exerciseLogs[0].notes = "-1+1"
        session.exerciseLogs[0].workoutExercise = WorkoutExercise(
            id: session.exerciseLogs[0].workoutExercise.id,
            exercise: Exercise(
                id: benchId,
                name: "@SUM(A1)",
                description: "",
                targetedMuscles: [.chest]
            )
        )

        let hevy = exporter.export(
            sessions: [session],
            exerciseName: { _ in "@SUM(A1)" },
            displayUnit: .pounds,
            format: .hevy
        )
        let hevyTable = DataTransferService.csvTable(from: Data(hevy.utf8))
        #expect(hevyTable?.rows[1][0] == "'=SUM(A1)")
        #expect(hevyTable?.rows[1][3] == "'+cmd")
        #expect(hevyTable?.rows[1][4] == "'@SUM(A1)")
        #expect(hevyTable?.rows[1][6] == "'-1+1")
        #expect(hevyTable?.rows[1][9] == "95")
        #expect(hevyTable?.rows[1][10] == "10")
        #expect(hevyTable?.rows[2][9] == "135")
        #expect(hevyTable?.rows[2][13] == "8")

        var strongSession = sampleSession()
        strongSession.workout.name = "\t=HYPERLINK(\"http://evil\")"
        strongSession.sessionNotes = "\r=1+1"
        strongSession.exerciseLogs[0].notes = "  =SUM(A1)"
        let strong = exporter.export(
            sessions: [strongSession],
            exerciseName: exerciseNames(),
            displayUnit: .pounds,
            format: .strong
        )
        let strongTable = DataTransferService.csvTable(from: Data(strong.utf8))
        #expect(strongTable?.rows[1][1] == "'\t=HYPERLINK(\"http://evil\")")
        #expect(strongTable?.rows[1][9] == "'  =SUM(A1)")
        #expect(strongTable?.rows[1][10] == "'\r=1+1")
        #expect(strongTable?.rows[1][5] == "95")
        #expect(strongTable?.rows[1][6] == "10")
        #expect(strongTable?.rows[1][2] == "2700")
    }

    @Test func neutralizeSpreadsheetFormulaCoversOwaspTriggers() {
        #expect(WorkoutCSVExporter.neutralizeSpreadsheetFormula("=SUM(A1)") == "'=SUM(A1)")
        #expect(WorkoutCSVExporter.neutralizeSpreadsheetFormula("+cmd") == "'+cmd")
        #expect(WorkoutCSVExporter.neutralizeSpreadsheetFormula("-1+1") == "'-1+1")
        #expect(WorkoutCSVExporter.neutralizeSpreadsheetFormula("@SUM") == "'@SUM")
        #expect(WorkoutCSVExporter.neutralizeSpreadsheetFormula("\tTAB") == "'\tTAB")
        #expect(WorkoutCSVExporter.neutralizeSpreadsheetFormula("\rCR") == "'\rCR")
        #expect(WorkoutCSVExporter.neutralizeSpreadsheetFormula("  =SUM(A1)") == "'  =SUM(A1)")
        #expect(WorkoutCSVExporter.neutralizeSpreadsheetFormula("Bench Press") == "Bench Press")
        #expect(WorkoutCSVExporter.escapeField("135") == "135")
        #expect(WorkoutCSVExporter.escapeTextField("-1+1") == "'-1+1")
    }

    @Test func rfc4180QuotesCommasQuotesNewlinesAndUnicode() {
        var session = sampleSession()
        session.workout.name = "Push, \"A\" 💪"
        session.sessionNotes = "Felt strong\r\nand steady — café"
        session.exerciseLogs[0].notes = "Pause\n2s, \"wide\""
        session.exerciseLogs[0].workoutExercise = WorkoutExercise(
            id: session.exerciseLogs[0].workoutExercise.id,
            exercise: Exercise(
                id: benchId,
                name: "ベンチプレス 🏋️‍♂️",
                description: "",
                targetedMuscles: [.chest]
            )
        )

        let csv = exporter.export(
            sessions: [session],
            exerciseName: { _ in "ベンチプレス 🏋️‍♂️" },
            displayUnit: .pounds,
            format: .hevy
        )
        #expect(csv.contains("\"Push, \"\"A\"\" 💪\""))
        #expect(csv.contains("\"Felt strong\r\nand steady — café\""))
        #expect(csv.unicodeScalars.contains("\r"))
        #expect(csv.contains("\"Pause\n2s, \"\"wide\"\"\""))
        #expect(csv.contains("ベンチプレス 🏋️‍♂️"))
        #expect(WorkoutCSVExporter.escapeField("Felt strong\r\nand steady") == "\"Felt strong\r\nand steady\"")

        let parsed = DataTransferService.csvTable(from: Data(csv.utf8))
        #expect(parsed?.rows[1][0] == "Push, \"A\" 💪")
        #expect(parsed?.rows[1][3] == "Felt strong\r\nand steady — café")
        #expect(parsed?.rows[1][4] == "ベンチプレス 🏋️‍♂️")
        #expect(parsed?.rows[1][6] == "Pause\n2s, \"wide\"")
        #expect(parsed?.rows[1][9] == "95")
    }

    @Test func largeHistoryExportWritesEveryExportableSet() {
        let sessionCount = 400
        let setsPerSession = 26
        var sessions: [WorkoutSession] = []
        sessions.reserveCapacity(sessionCount)
        for index in 0..<sessionCount {
            sessions.append(sampleSession(startHour: 7, workoutName: "Block \(index)"))
            let last = sessions[sessions.count - 1]
            var expanded = last
            let extraSets = (0..<(setsPerSession - last.exerciseLogs[0].loggedSets.count)).map { offset in
                LoggedSet(
                    id: UUID(),
                    weight: 135,
                    reps: 8,
                    restTime: 90,
                    timestamp: last.startTime.addingTimeInterval(TimeInterval(offset)),
                    setType: .working
                )
            }
            expanded.exerciseLogs[0].loggedSets.append(contentsOf: extraSets)
            sessions[sessions.count - 1] = expanded
        }
        let totalSets = sessions.reduce(0) { $0 + $1.exerciseLogs[0].loggedSets.count }
        #expect(totalSets > 10_000)

        let csv = exporter.export(
            sessions: sessions,
            exerciseName: exerciseNames(),
            displayUnit: .kilograms,
            format: .hevy
        )
        let lines = csv.split(separator: "\n", omittingEmptySubsequences: false)
        #expect(lines.count == totalSets + 1)
        #expect(csv.contains("weight_kg"))
        #expect(lines[1].contains("CSV Export Bench"))
    }

    // MARK: - Fixtures

    private func exerciseNames() -> @Sendable (UUID) -> String? {
        let benchId = self.benchId
        let curlId = self.curlId
        return { id in
            if id == benchId { return "CSV Export Bench" }
            if id == curlId { return "CSV Export Curl" }
            return nil
        }
    }

    private func sampleSession(
        startHour: Int = 7,
        workoutName: String = "Push",
        workingWeightLb: Double = 135
    ) -> WorkoutSession {
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = 18
        components.hour = startHour
        components.minute = 30
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let start = calendar.date(from: components) ?? Date(timeIntervalSince1970: 1_766_046_600)
        let exercise = Exercise(
            id: benchId,
            name: "CSV Export Bench",
            description: "",
            targetedMuscles: [.chest],
            isCustom: true
        )
        let workoutExercise = WorkoutExercise(id: UUID(), exercise: exercise)
        let sets = [
            LoggedSet(id: UUID(), weight: 95, reps: 10, restTime: 60, timestamp: start, setType: .warmup),
            LoggedSet(id: UUID(), weight: workingWeightLb, reps: 8, restTime: 90, timestamp: start, setType: .working, rpe: 8),
            LoggedSet(id: UUID(), weight: workingWeightLb, reps: 8, restTime: 90, timestamp: start, setType: .working, rpe: 8),
            LoggedSet(id: UUID(), weight: workingWeightLb, reps: 8, restTime: 90, timestamp: start, setType: .working, rpe: 8.5),
        ]
        let log = ExerciseLog(
            id: UUID(),
            workoutExercise: workoutExercise,
            loggedSets: sets,
            notes: "Controlled"
        )
        return WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: workoutName, exercises: [workoutExercise]),
            startTime: start,
            endTime: start.addingTimeInterval(2_700),
            exerciseLogs: [log],
            sessionNotes: "Main session"
        )
    }
}

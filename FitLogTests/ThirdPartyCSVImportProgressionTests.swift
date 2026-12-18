//
//  ThirdPartyCSVImportProgressionTests.swift
//  FitLogTests
//
//  Hevy / Strong CSV import: detection, units, set types, dates, linking, merge, progression.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite("Third-party CSV import", .serialized)
@MainActor
struct ThirdPartyCSVImportProgressionTests {

    // MARK: - Detection and FitLog compatibility

    @Test func detectsHevyStrongAndFitLogHeaders() throws {
        let hevy = """
        \u{FEFF}title;start_time;end_time;exercise_title;set_index;set_type;weight_kg;reps;rpe
        Push;2026-12-18 07:30:00;2026-12-18 08:15:00;Bench Press (Barbell);0;normal;100;5;8
        """
        #expect(DataTransferService.detectCSVSource(in: Data(hevy.utf8)) == .hevy)

        let strong = """
        DATE,Workout Name,Exercise Name,Set Order,Weight (lbs),Reps,RPE
        2026-12-18 07:30:00,Push,Bench Press (Barbell),1,135,8,8
        """
        #expect(DataTransferService.detectCSVSource(in: Data(strong.utf8)) == .strong)

        let snapshot = try fitLogSnapshot(weight: 135, reps: 8, workout: "Push", exercise: "Bench")
        let exported = try DataTransferService.makeExportData(format: .csv, snapshot: snapshot)
        #expect(DataTransferService.detectCSVSource(in: exported) == .fitlog)

        let imported = try DataTransferService.importSnapshot(from: exported, format: .csv)
        #expect(imported.sessions.count == 1)
        #expect(imported.sessions[0].workout.name == "Push")
        let set = try #require(imported.sessions[0].exerciseLogs.first?.loggedSets.first)
        #expect(set.weight == 135)
        #expect(set.reps == 8)
        #expect(set.isWarmup == false)
        #expect(set.setType == .working)
    }

    @Test func fitLogCSVImportStillOverwrites() throws {
        let dm = try makeDataManager()
        var program = dm.trainingProgram
        program.sessionsPerWeek = 6
        dm.trainingProgram = program
        let existing = completedSession(name: "Keep Me", hour: 12)
        dm.completedSessions = [existing]

        let snapshot = try fitLogSnapshot(weight: 95, reps: 5, workout: "Restore", exercise: "Curl")
        let exported = try DataTransferService.makeExportData(format: .csv, snapshot: snapshot)
        let result = try dm.dataTransferService.importData(exported, format: .csv)
        guard case .fullRestore = result else {
            Issue.record("FitLog CSV should take the full-restore path")
            return
        }
        #expect(dm.completedSessions.count == 1)
        #expect(dm.completedSessions[0].workout.name == "Restore")
        #expect(dm.completedSessions.contains { $0.id == existing.id } == false)
        #expect(dm.globalExercises.contains { $0.name == "Barbell Bench Press" } == false)
        #expect(dm.trainingProgram.sessionsPerWeek == 3)
    }

    // MARK: - Units

    @Test func convertsHevyKilogramsAndPounds() throws {
        let dm = try makeDataManager()
        let kg = try importHevy(
            into: dm,
            weightColumn: "weight_kg",
            rows: [hevyRow(exercise: "Bench Press (Barbell)", setIndex: 0, setType: "normal", weight: "100", reps: 5)]
        )
        let kgSet = try workingSet(in: kg, libraryName: "Barbell Bench Press")
        #expect(abs(kgSet.weight - (100 * WeightStoreConversion.poundsPerKilogram)) < 0.001)
        #expect(abs(kgSet.weight - 220.46) < 0.01)

        let fresh = try makeDataManager()
        let lb = try importHevy(
            into: fresh,
            weightColumn: "weight_lbs",
            rows: [hevyRow(exercise: "Bench Press (Barbell)", setIndex: 0, setType: "normal", weight: "225", reps: 5)]
        )
        let lbSet = try workingSet(in: lb, libraryName: "Barbell Bench Press")
        #expect(lbSet.weight == 225)
    }

    @Test func convertsStrongWeightByHeaderOrExplicitUnit() throws {
        let plainKg = try importStrong(
            rows: [strongRow(exercise: "Bench Press (Barbell)", order: "1", weight: "100", reps: 5)],
            weightHeader: "Weight",
            plainUnit: .kilograms
        )
        let plainKgSet = try workingSet(in: plainKg, libraryName: "Barbell Bench Press")
        #expect(abs(plainKgSet.weight - (100 * WeightStoreConversion.poundsPerKilogram)) < 0.001)

        let plainLb = try importStrong(
            rows: [strongRow(exercise: "Bench Press (Barbell)", order: "1", weight: "225", reps: 5)],
            weightHeader: "Weight",
            plainUnit: .pounds
        )
        let plainLbSet = try workingSet(in: plainLb, libraryName: "Barbell Bench Press")
        #expect(plainLbSet.weight == 225)

        let headerKg = try importStrong(
            rows: [strongRow(exercise: "Bench Press (Barbell)", order: "1", weight: "100", reps: 5)],
            weightHeader: "Weight (kg)",
            plainUnit: .pounds
        )
        let headerKgSet = try workingSet(in: headerKg, libraryName: "Barbell Bench Press")
        #expect(abs(headerKgSet.weight - (100 * WeightStoreConversion.poundsPerKilogram)) < 0.001)

        let headerLb = try importStrong(
            rows: [strongRow(exercise: "Bench Press (Barbell)", order: "1", weight: "225", reps: 5)],
            weightHeader: "Weight (lbs)",
            plainUnit: .kilograms
        )
        let headerLbSet = try workingSet(in: headerLb, libraryName: "Barbell Bench Press")
        #expect(headerLbSet.weight == 225)
    }

    @Test func strongWeightUnitColumnOverridesPlainWeightDefault() throws {
        let dm = try makeDataManager()
        let csv = """
        Date,Workout Name,Duration,Exercise Name,Set Order,Weight,Weight Unit,Reps,RPE
        2026-12-18 07:30:00,Push,45m,Bench Press (Barbell),1,100,kg,5,8
        """
        let summary = try DataTransferService.importThirdPartyCSV(
            Data(csv.utf8),
            library: dm.globalExercises,
            strongPlainWeightUnit: .pounds
        )
        let set = try workingSet(in: summary, libraryName: "Barbell Bench Press")
        #expect(abs(set.weight - (100 * WeightStoreConversion.poundsPerKilogram)) < 0.001)
        let session = try #require(summary.sessions.first)
        let end = try #require(session.endTime)
        #expect(end.timeIntervalSince(session.startTime) == 45 * 60)
    }

    @Test func quotedMultilineNoteKeepsFollowingColumns() throws {
        let dm = try makeDataManager()
        let csv = """
        title,start_time,end_time,description,exercise_title,set_index,set_type,weight_lbs,reps,rpe
        Push,"18 Dec 2026, 07:30","18 Dec 2026, 08:00","Felt strong
        and steady",Bench Press (Barbell),0,normal,135,8,8
        """
        let summary = try DataTransferService.importThirdPartyCSV(
            Data(csv.utf8),
            library: dm.globalExercises
        )
        #expect(summary.skippedRows == 0)
        #expect(summary.sessions.count == 1)
        let set = try workingSet(in: summary, libraryName: "Barbell Bench Press")
        #expect(set.weight == 135)
        #expect(set.reps == 8)
    }

    @Test func mergeUpdatesStoredPersonalRecordsFromImportedWorkingSets() throws {
        let dm = try makeDataManager()
        let csv = hevyCSV(
            weightColumn: "weight_lbs",
            rows: [
                hevyRow(exercise: "Bench Press (Barbell)", setIndex: 0, setType: "warmup", weight: "315", reps: 3),
                hevyRow(exercise: "Bench Press (Barbell)", setIndex: 1, setType: "normal", weight: "225", reps: 5),
            ]
        )
        _ = try dm.dataTransferService.importData(Data(csv.utf8), format: .csv)
        let bench = try #require(dm.globalExercises.first { $0.name == "Barbell Bench Press" })
        let best = dm.prStore.bestValues(forExerciseId: bench.id)
        #expect(best.maxWeight == 225.0)
    }

    @Test func strayQuoteDoesNotSwallowTheNextWorkoutRow() throws {
        let dm = try makeDataManager()
        let csv = """
        title,start_time,end_time,exercise_title,set_index,set_type,weight_lbs,reps,rpe
        Push,"18 Dec 2026, 07:30","18 Dec 2026, 08:00",Bench "Press (Barbell),0,normal,135,8,8
        Pull,"18 Dec 2026, 18:00","18 Dec 2026, 18:40",Bent Over Row (Barbell),0,normal,135,8,8
        """
        let summary = try DataTransferService.importThirdPartyCSV(
            Data(csv.utf8),
            library: dm.globalExercises
        )
        #expect(summary.sessions.count == 2)
        #expect(Set(summary.sessions.map(\.workout.name)) == Set(["Push", "Pull"]))
    }

    @Test func semicolonInsideCommaFileDoesNotOpenAQuotedRegion() throws {
        let dm = try makeDataManager()
        let csv = """
        title,start_time,end_time,exercise_title,set_index,set_type,weight_lbs,reps,rpe
        Push,"18 Dec 2026, 07:30","18 Dec 2026, 08:00",Bench; "Press,0,normal,135,8,8
        Pull,"18 Dec 2026, 18:00","18 Dec 2026, 18:40",Bent Over Row (Barbell),0,normal,135,8,8
        """
        let summary = try DataTransferService.importThirdPartyCSV(
            Data(csv.utf8),
            library: dm.globalExercises
        )
        #expect(summary.sessions.count == 2)
        #expect(Set(summary.sessions.map(\.workout.name)) == Set(["Push", "Pull"]))
    }

    @Test func importKeepsPersonalRecordFromTheWorkoutInProgress() throws {
        let dm = try makeDataManager()
        let bench = try #require(dm.globalExercises.first { $0.name == "Barbell Bench Press" })
        let activeSet = LoggedSet(
            id: UUID(),
            weight: 315,
            reps: 3,
            restTime: 90,
            timestamp: Date(),
            setType: .working
        )
        let workoutExercise = WorkoutExercise(id: UUID(), exercise: bench, recommendedSets: 3, recommendedReps: "3-5")
        let active = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Live Push", exercises: [workoutExercise]),
            startTime: Date(),
            endTime: nil,
            exerciseLogs: [ExerciseLog(id: UUID(), workoutExercise: workoutExercise, loggedSets: [activeSet])]
        )
        #expect(dm.sessionStore.upsertActiveSession(active))
        _ = dm.prStore.updateIfPR(
            set: activeSet,
            exerciseId: bench.id,
            exerciseName: bench.name,
            sessionId: active.id
        )

        let csv = hevyCSV(
            weightColumn: "weight_lbs",
            rows: [hevyRow(exercise: "Bench Press (Barbell)", setIndex: 0, setType: "normal", weight: "135", reps: 8)]
        )
        _ = try dm.dataTransferService.importData(Data(csv.utf8), format: .csv)

        #expect(dm.prStore.bestValues(forExerciseId: bench.id).maxWeight == 315.0)
        #expect(dm.sessionStore.loadActiveSession()?.id == active.id)
    }

    @Test func skipsNonNumericWeightWithoutCorruptingNeighbors() throws {
        let dm = try makeDataManager()
        let summary = try importHevy(
            into: dm,
            weightColumn: "weight_lbs",
            rows: [
                hevyRow(exercise: "Bench Press (Barbell)", setIndex: 0, setType: "normal", weight: "heavy", reps: 5),
                hevyRow(exercise: "Bench Press (Barbell)", setIndex: 1, setType: "normal", weight: "135", reps: 8),
            ]
        )
        #expect(summary.skippedRows == 1)
        let sets = try sets(in: summary, libraryName: "Barbell Bench Press")
        #expect(sets.count == 1)
        #expect(sets[0].weight == 135)
        #expect(sets[0].reps == 8)
    }

    // MARK: - Set types and RPE

    @Test func mapsHevySetTypes() throws {
        let dm = try makeDataManager()
        let summary = try importHevy(
            into: dm,
            weightColumn: "weight_lbs",
            rows: [
                hevyRow(exercise: "Bench Press (Barbell)", setIndex: 0, setType: "warmup", weight: "95", reps: 10),
                hevyRow(exercise: "Bench Press (Barbell)", setIndex: 1, setType: "dropset", weight: "185", reps: 8),
                hevyRow(exercise: "Bench Press (Barbell)", setIndex: 2, setType: "failure", weight: "205", reps: 4),
                hevyRow(exercise: "Bench Press (Barbell)", setIndex: 3, setType: "normal", weight: "175", reps: 6, rpe: "8.5"),
            ]
        )
        let logged = try sets(in: summary, libraryName: "Barbell Bench Press")
        #expect(logged.map(\.setType) == [.warmup, .dropSet, .failure, .working])
        #expect(logged[0].countsTowardLoadPRMetrics == false)
        #expect(logged[1].setType == .dropSet)
        #expect(logged[2].setType == .failure)
        #expect(logged[3].rpe == 8.5)
    }

    @Test func mapsStrongSetOrderMarkers() throws {
        let summary = try importStrong(
            rows: [
                strongRow(exercise: "Bench Press (Barbell)", order: "W", weight: "95", reps: 10),
                strongRow(exercise: "Bench Press (Barbell)", order: "1", weight: "185", reps: 5),
                strongRow(exercise: "Bench Press (Barbell)", order: "F", weight: "205", reps: 3),
                strongRow(exercise: "Bench Press (Barbell)", order: "D", weight: "135", reps: 8),
            ],
            weightHeader: "Weight (lbs)",
            plainUnit: .pounds
        )
        let logged = try sets(in: summary, libraryName: "Barbell Bench Press")
        #expect(logged.map(\.setType) == [.warmup, .working, .failure, .dropSet])
        #expect(logged[0].countsTowardLoadPRMetrics == false)
    }

    @Test func importsRPEInsideOneToTenOnly() throws {
        let dm = try makeDataManager()
        let summary = try importHevy(
            into: dm,
            weightColumn: "weight_lbs",
            rows: [
                hevyRow(exercise: "Bench Press (Barbell)", setIndex: 0, setType: "normal", weight: "135", reps: 8, rpe: "8"),
                hevyRow(exercise: "Bench Press (Barbell)", setIndex: 1, setType: "normal", weight: "135", reps: 8, rpe: "11"),
                hevyRow(exercise: "Bench Press (Barbell)", setIndex: 2, setType: "normal", weight: "135", reps: 8, rpe: "0"),
            ]
        )
        let logged = try sets(in: summary, libraryName: "Barbell Bench Press")
        #expect(logged.map(\.rpe) == [8.0, nil, nil])
    }

    // MARK: - Dates and grouping

    @Test func parsesHevyDateAndSkipsInvalidDates() throws {
        let dm = try makeDataManager()
        let summary = try importHevy(
            into: dm,
            weightColumn: "weight_lbs",
            rows: [
                hevyRow(
                    exercise: "Bench Press (Barbell)",
                    setIndex: 0,
                    setType: "normal",
                    weight: "135",
                    reps: 8,
                    start: "18 Dec 2026, 07:30",
                    end: "18 Dec 2026, 08:15"
                ),
                hevyRow(
                    title: "Garbage",
                    exercise: "Not A Real Date Lift",
                    setIndex: 0,
                    setType: "normal",
                    weight: "100",
                    reps: 8,
                    start: "not-a-date",
                    end: "not-a-date"
                ),
            ]
        )
        #expect(summary.skippedRows == 1)
        #expect(summary.sessions.count == 1)
        let session = try #require(summary.sessions.first)
        expectClock(session.startTime, year: 2026, month: 12, day: 18, hour: 7, minute: 30)
        expectClock(try #require(session.endTime), year: 2026, month: 12, day: 18, hour: 8, minute: 15)
        #expect(session.isCompleted)
        #expect(summary.unmatchedExerciseNames.contains("Not A Real Date Lift") == false)
    }

    @Test func keepsTwoWorkoutsOnTheSameDaySeparate() throws {
        let dm = try makeDataManager()
        let summary = try importHevy(
            into: dm,
            weightColumn: "weight_lbs",
            rows: [
                hevyRow(
                    title: "Push",
                    exercise: "Bench Press (Barbell)",
                    setIndex: 0,
                    setType: "normal",
                    weight: "135",
                    reps: 8,
                    start: "18 Dec 2026, 07:30",
                    end: "18 Dec 2026, 08:15"
                ),
                hevyRow(
                    title: "Push",
                    exercise: "Bench Press (Barbell)",
                    setIndex: 0,
                    setType: "normal",
                    weight: "155",
                    reps: 5,
                    start: "18 Dec 2026, 18:00",
                    end: "18 Dec 2026, 18:45"
                ),
            ]
        )
        #expect(summary.sessions.count == 2)
        let allNamedPush = summary.sessions.allSatisfy { $0.workout.name == "Push" }
        #expect(allNamedPush)
        let hours = Set(summary.sessions.map { Calendar.current.component(.hour, from: $0.startTime) })
        #expect(hours == Set([7, 18]))
        let calendar = Calendar.current
        #expect(calendar.isDate(summary.sessions[0].startTime, inSameDayAs: summary.sessions[1].startTime))
        let allCompleted = summary.sessions.allSatisfy { $0.endTime != nil && $0.isCompleted }
        #expect(allCompleted)
    }

    // MARK: - Linking, merge, progression

    @Test func linksEquipmentSuffixesToLibraryExercises() throws {
        let dm = try makeDataManager()
        let bench = try #require(dm.globalExercises.first { $0.name == "Barbell Bench Press" })
        let squat = try #require(dm.globalExercises.first { $0.name == "Back Squat (High Bar)" })
        let deadlift = try #require(dm.globalExercises.first { $0.name == "Deadlift (Conventional)" })
        let dumbbellBench = try #require(dm.globalExercises.first { $0.name == "Dumbbell Bench Press" })
        let cableFly = try #require(dm.globalExercises.first { $0.name == "Cable Crossover" })
        let legPress = try #require(dm.globalExercises.first { $0.name == "Leg Press" })
        let libraryCount = dm.globalExercises.count

        let summary = try importHevy(
            into: dm,
            weightColumn: "weight_lbs",
            rows: [
                hevyRow(exercise: "Bench Press (Barbell)", setIndex: 0, setType: "normal", weight: "135", reps: 8),
                hevyRow(exercise: "Squat (Barbell)", setIndex: 0, setType: "normal", weight: "185", reps: 5),
                hevyRow(exercise: "Deadlift (Barbell)", setIndex: 0, setType: "normal", weight: "225", reps: 5),
                hevyRow(exercise: "Bench Press (Dumbbell)", setIndex: 0, setType: "normal", weight: "60", reps: 10),
                hevyRow(exercise: "Crossover (Cable)", setIndex: 0, setType: "normal", weight: "40", reps: 12),
                hevyRow(exercise: "Leg Press (Machine)", setIndex: 0, setType: "normal", weight: "360", reps: 10),
            ]
        )
        dm.mergeImportedSessions(summary.sessions)

        #expect(exerciseID(named: "Barbell Bench Press", in: summary) == bench.id)
        #expect(exerciseID(named: "Back Squat (High Bar)", in: summary) == squat.id)
        #expect(exerciseID(named: "Deadlift (Conventional)", in: summary) == deadlift.id)
        #expect(exerciseID(named: "Dumbbell Bench Press", in: summary) == dumbbellBench.id)
        #expect(exerciseID(named: "Cable Crossover", in: summary) == cableFly.id)
        #expect(exerciseID(named: "Leg Press", in: summary) == legPress.id)
        #expect(summary.linked == 6)
        #expect(summary.custom == 0)
        #expect(summary.unmatchedExerciseNames.isEmpty)
        #expect(dm.globalExercises.count == libraryCount)
        #expect(dm.globalExercises.first { $0.id == bench.id }?.name == "Barbell Bench Press")
    }

    @Test func mergePreservesHistoryProgramAndMarksSessionsComplete() throws {
        let dm = try makeDataManager()
        let existing = completedSession(name: "Already Logged", hour: 6)
        dm.completedSessions = [existing]
        var program = dm.trainingProgram
        program.sessionsPerWeek = 6
        program.cyclePhaseOffset = 4
        dm.trainingProgram = program
        let dynamic = sampleDynamicState()
        dm.dynamicProgramState = dynamic
        let originalExerciseIDs = Set(dm.globalExercises.map(\.id))

        let summary = try importHevy(
            into: dm,
            weightColumn: "weight_lbs",
            rows: [
                hevyRow(
                    exercise: "Bench Press (Barbell)",
                    setIndex: 0,
                    setType: "normal",
                    weight: "135",
                    reps: 8,
                    start: "18 Dec 2026, 07:30",
                    end: "18 Dec 2026, 08:15"
                ),
            ]
        )
        let result = try dm.dataTransferService.importData(Data(hevyCSV(weightColumn: "weight_lbs", rows: [
            hevyRow(
                exercise: "Bench Press (Barbell)",
                setIndex: 0,
                setType: "normal",
                weight: "135",
                reps: 8,
                start: "18 Dec 2026, 07:30",
                end: "18 Dec 2026, 08:15"
            ),
        ]).utf8), format: .csv)
        guard case .thirdParty(let applied) = result else {
            Issue.record("Hevy CSV should merge")
            return
        }

        #expect(applied.sessions.count == summary.sessions.count)
        let imported = try #require(dm.completedSessions.first { $0.workout.name == "Push" })
        #expect(imported.endTime != nil)
        #expect(imported.isCompleted)
        #expect(dm.completedSessions.contains { $0.id == existing.id })
        #expect(dm.trainingProgram.sessionsPerWeek == 6)
        #expect(dm.trainingProgram.cyclePhaseOffset == 4)
        #expect(dm.dynamicProgramState == dynamic)
        #expect(originalExerciseIDs.isSubset(of: Set(dm.globalExercises.map(\.id))))
        let bench = try #require(dm.globalExercises.first { $0.name == "Barbell Bench Press" })
        let history = ProgressionAdvisor.lastWorkingSets(forExerciseId: bench.id, from: dm.completedSessions)
        #expect(history.isEmpty == false)
    }

    @Test func reimportingTheSameFileDoesNotDuplicateSessions() throws {
        let dm = try makeDataManager()
        let csv = hevyCSV(
            weightColumn: "weight_lbs",
            rows: [
                hevyRow(exercise: "Bench Press (Barbell)", setIndex: 0, setType: "normal", weight: "135", reps: 8),
                hevyRow(exercise: "Zercher Carry Special", setIndex: 0, setType: "normal", weight: "95", reps: 6),
            ]
        )
        _ = try dm.dataTransferService.importData(Data(csv.utf8), format: .csv)
        let afterFirst = dm.completedSessions.count
        let customCount = dm.globalExercises.filter(\.isCustom).count
        _ = try dm.dataTransferService.importData(Data(csv.utf8), format: .csv)
        #expect(dm.completedSessions.count == afterFirst)
        #expect(dm.globalExercises.filter(\.isCustom).count == customCount)
        #expect(afterFirst == 1)
    }

    @Test func summaryCountsSessionsLinksCustomsAndSkips() throws {
        let dm = try makeDataManager()
        let summary = try importHevy(
            into: dm,
            weightColumn: "weight_lbs",
            rows: [
                hevyRow(exercise: "Bench Press (Barbell)", setIndex: 0, setType: "normal", weight: "135", reps: 8),
                hevyRow(exercise: "Bench Press (Barbell)", setIndex: 1, setType: "normal", weight: "135", reps: 8),
                hevyRow(exercise: "Zercher Carry Special", setIndex: 0, setType: "normal", weight: "95", reps: 6),
                hevyRow(
                    title: "Broken",
                    exercise: "Skipped Lift",
                    setIndex: 0,
                    setType: "normal",
                    weight: "100",
                    reps: 5,
                    start: "not-a-date",
                    end: "not-a-date"
                ),
            ]
        )
        #expect(summary.source == .hevy)
        #expect(summary.sessions.count == 1)
        #expect(summary.linked == 1)
        #expect(summary.custom == 1)
        #expect(summary.skippedRows == 1)
        #expect(summary.unmatchedExerciseNames == ["Zercher Carry Special"])
        let range = try #require(summary.dateRange)
        expectClock(range.lowerBound, year: 2026, month: 12, day: 18, hour: 7, minute: 30)
        expectClock(range.upperBound, year: 2026, month: 12, day: 18, hour: 8, minute: 0)
    }

    @Test func progressionIncreaseHoldAndDecreaseFromImportedSets() throws {
        let increase = try progression(afterHevyReps: 12)
        #expect(increase?.direction == .increase)
        #expect(increase?.suggestedWeight == 140.0)

        let hold = try progression(afterHevyReps: 10)
        #expect(hold?.direction == .hold)
        #expect(hold?.suggestedWeight == 135.0)

        let decrease = try progression(afterHevyReps: 6)
        #expect(decrease?.direction == .decrease)
        #expect(decrease?.suggestedWeight == 130.0)
    }

    @Test func lastWorkingSetsReturnsImportedSetsMostRecentFirst() throws {
        let dm = try makeDataManager()
        let csv = hevyCSV(
            weightColumn: "weight_lbs",
            rows: [
                hevyRow(
                    title: "Older",
                    exercise: "Bench Press (Barbell)",
                    setIndex: 0,
                    setType: "normal",
                    weight: "100",
                    reps: 8,
                    start: "01 Dec 2026, 07:30",
                    end: "01 Dec 2026, 08:00"
                ),
                hevyRow(
                    title: "Newer",
                    exercise: "Bench Press (Barbell)",
                    setIndex: 0,
                    setType: "warmup",
                    weight: "185",
                    reps: 5,
                    start: "18 Dec 2026, 07:30",
                    end: "18 Dec 2026, 08:15"
                ),
                hevyRow(
                    title: "Newer",
                    exercise: "Bench Press (Barbell)",
                    setIndex: 1,
                    setType: "normal",
                    weight: "135",
                    reps: 10,
                    start: "18 Dec 2026, 07:30",
                    end: "18 Dec 2026, 08:15"
                ),
                hevyRow(
                    title: "Newer",
                    exercise: "Bench Press (Barbell)",
                    setIndex: 2,
                    setType: "normal",
                    weight: "135",
                    reps: 8,
                    start: "18 Dec 2026, 07:30",
                    end: "18 Dec 2026, 08:15"
                ),
            ]
        )
        _ = try dm.dataTransferService.importData(Data(csv.utf8), format: .csv)
        let bench = try #require(dm.globalExercises.first { $0.name == "Barbell Bench Press" })
        let sets = ProgressionAdvisor.lastWorkingSets(forExerciseId: bench.id, from: dm.completedSessions, limit: 5)
        #expect(sets.map(\.weight) == [135.0, 135.0, 100.0])
        #expect(sets.map(\.reps) == [10, 8, 8])
        let allWorkingTypes = sets.allSatisfy { $0.setType == .working }
        #expect(allWorkingTypes)
    }

    @Test func warmupHeavierThanWorkingSetsDoesNotSetTheTopWeight() throws {
        let dm = try makeDataManager()
        let rows = [
            hevyRow(exercise: "Bench Press (Barbell)", setIndex: 0, setType: "warmup", weight: "315", reps: 5),
            hevyRow(exercise: "Bench Press (Barbell)", setIndex: 1, setType: "normal", weight: "135", reps: 12),
            hevyRow(exercise: "Bench Press (Barbell)", setIndex: 2, setType: "normal", weight: "135", reps: 12),
            hevyRow(exercise: "Bench Press (Barbell)", setIndex: 3, setType: "normal", weight: "135", reps: 12),
        ]
        _ = try dm.dataTransferService.importData(Data(hevyCSV(weightColumn: "weight_lbs", rows: rows).utf8), format: .csv)
        let bench = try #require(dm.globalExercises.first { $0.name == "Barbell Bench Press" })
        let suggestion = dm.progressionSuggestion(for: libraryBenchRow(bench))
        #expect(suggestion?.direction == .increase)
        #expect(suggestion?.suggestedWeight == 140.0)

        let working = ProgressionAdvisor.lastWorkingSets(forExerciseId: bench.id, from: dm.completedSessions)
        let workingWeightsAre135 = working.allSatisfy { $0.weight == 135 }
        #expect(workingWeightsAre135)
        let workingSetsCountTowardLoad = working.allSatisfy(\.countsTowardLoadPRMetrics)
        #expect(workingSetsCountTowardLoad)
    }

    @Test func bodyweightImportDoesNotSuggestProgression() throws {
        let dm = try makeDataManager()
        _ = try dm.dataTransferService.importData(
            Data(hevyCSV(
                weightColumn: "weight_lbs",
                rows: [hevyRow(exercise: "Bench Press (Barbell)", setIndex: 0, setType: "normal", weight: "0", reps: 12)]
            ).utf8),
            format: .csv
        )
        let bench = try #require(dm.globalExercises.first { $0.name == "Barbell Bench Press" })
        let logged = try #require(
            dm.completedSessions.flatMap(\.exerciseLogs).flatMap(\.loggedSets).first { $0.reps == 12 }
        )
        #expect(logged.weight == 0)
        #expect(dm.progressionSuggestion(for: libraryBenchRow(bench)) == nil)
    }

    // MARK: - Fixtures

    private func makeDataManager() throws -> DataManager {
        let schema = Schema(FitLogSchemaV6.models)
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        return DataManager(modelContainer: container)
    }

    private func libraryBenchRow(_ bench: Exercise) -> WorkoutExercise {
        WorkoutExercise(
            id: UUID(),
            exercise: bench,
            defaultRestTime: 90,
            recommendedSets: 3,
            recommendedReps: "8-12"
        )
    }

    private func progression(afterHevyReps reps: Int) throws -> ProgressionSuggestion? {
        let dm = try makeDataManager()
        let rows = (0..<3).map { index in
            hevyRow(
                exercise: "Bench Press (Barbell)",
                setIndex: index,
                setType: "normal",
                weight: "135",
                reps: reps
            )
        }
        _ = try dm.dataTransferService.importData(Data(hevyCSV(weightColumn: "weight_lbs", rows: rows).utf8), format: .csv)
        let bench = try #require(dm.globalExercises.first { $0.name == "Barbell Bench Press" })
        return dm.progressionSuggestion(for: libraryBenchRow(bench))
    }

    @discardableResult
    private func importHevy(
        into dataManager: DataManager,
        weightColumn: String,
        rows: [String]
    ) throws -> ThirdPartyCSVImportSummary {
        try DataTransferService.importThirdPartyCSV(
            Data(hevyCSV(weightColumn: weightColumn, rows: rows).utf8),
            library: dataManager.globalExercises
        )
    }

    private func importStrong(
        rows: [String],
        weightHeader: String,
        plainUnit: WeightDisplayUnit
    ) throws -> ThirdPartyCSVImportSummary {
        let dm = try makeDataManager()
        let header = "Date,Workout Name,Exercise Name,Set Order,\(weightHeader),Reps,RPE"
        let csv = ([header] + rows).joined(separator: "\n")
        return try DataTransferService.importThirdPartyCSV(
            Data(csv.utf8),
            library: dm.globalExercises,
            strongPlainWeightUnit: plainUnit
        )
    }

    private func hevyCSV(weightColumn: String, rows: [String]) -> String {
        let header = "title,start_time,end_time,exercise_title,set_index,set_type,\(weightColumn),reps,rpe"
        return ([header] + rows).joined(separator: "\n")
    }

    private func hevyRow(
        title: String = "Push",
        exercise: String,
        setIndex: Int,
        setType: String,
        weight: String,
        reps: Int,
        rpe: String = "",
        start: String = "18 Dec 2026, 07:30",
        end: String = "18 Dec 2026, 08:00"
    ) -> String {
        [
            csvField(title),
            csvField(start),
            csvField(end),
            csvField(exercise),
            "\(setIndex)",
            setType,
            weight,
            "\(reps)",
            rpe,
        ].joined(separator: ",")
    }

    private func strongRow(
        exercise: String,
        order: String,
        weight: String,
        reps: Int,
        date: String = "2026-12-18 07:30:00",
        workout: String = "Push",
        rpe: String = "8"
    ) -> String {
        [date, csvField(workout), csvField(exercise), order, weight, "\(reps)", rpe].joined(separator: ",")
    }

    private func csvField(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") {
            return "\"\(value.replacingOccurrences(of: "\"", with: "\"\""))\""
        }
        return value
    }

    private func sets(in summary: ThirdPartyCSVImportSummary, libraryName: String) throws -> [LoggedSet] {
        let log = try #require(summary.sessions.flatMap(\.exerciseLogs).first {
            $0.workoutExercise.snapshot?.nameAtTimeOfLog == libraryName
        })
        return log.loggedSets
    }

    private func workingSet(in summary: ThirdPartyCSVImportSummary, libraryName: String) throws -> LoggedSet {
        let logged = try sets(in: summary, libraryName: libraryName)
        return try #require(logged.first { $0.setType == .working })
    }

    private func exerciseID(named libraryName: String, in summary: ThirdPartyCSVImportSummary) -> UUID? {
        summary.sessions
            .flatMap(\.exerciseLogs)
            .first { $0.workoutExercise.snapshot?.nameAtTimeOfLog == libraryName }?
            .workoutExercise.exerciseId
    }

    private func expectClock(
        _ date: Date,
        year: Int,
        month: Int,
        day: Int,
        hour: Int,
        minute: Int
    ) {
        let calendar = Calendar.current
        #expect(calendar.component(.year, from: date) == year)
        #expect(calendar.component(.month, from: date) == month)
        #expect(calendar.component(.day, from: date) == day)
        #expect(calendar.component(.hour, from: date) == hour)
        #expect(calendar.component(.minute, from: date) == minute)
    }

    private func completedSession(name: String, hour: Int) -> WorkoutSession {
        var components = DateComponents()
        components.year = 2026
        components.month = 1
        components.day = 2
        components.hour = hour
        let start = Calendar.current.date(from: components) ?? Date(timeIntervalSince1970: 0)
        return WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: name, exercises: []),
            startTime: start,
            endTime: start.addingTimeInterval(600),
            exerciseLogs: []
        )
    }

    private func fitLogSnapshot(weight: Double, reps: Int, workout: String, exercise: String) throws -> BackupSnapshot {
        var components = DateComponents()
        components.year = 2026
        components.month = 6
        components.day = 1
        components.hour = 9
        let date = try #require(Calendar.current.date(from: components))
        let model = Exercise(
            id: UUID(),
            name: exercise,
            description: "",
            targetedMuscles: [.chest],
            isCustom: true
        )
        let workoutExercise = WorkoutExercise(id: UUID(), exercise: model, recommendedSets: 3, recommendedReps: "8-12")
        let set = LoggedSet(id: UUID(), weight: weight, reps: reps, restTime: 90, timestamp: date, isWarmup: false)
        let session = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: workout, exercises: [workoutExercise]),
            startTime: date,
            endTime: date,
            exerciseLogs: [ExerciseLog(id: UUID(), workoutExercise: workoutExercise, loggedSets: [set])]
        )
        return BackupSnapshot(
            schemaVersion: currentSchemaVersion,
            exercises: [model],
            workouts: [session.workout],
            sessions: [session],
            program: TrainingProgramState.empty(anchorDayKey: "2026-06-01"),
            displayNames: [:]
        )
    }

    private func sampleDynamicState() -> DynamicProgramState {
        let program = DynamicProgram(
            name: "Keep Me",
            blocks: [
                ProgramBlock(
                    name: "Base",
                    focus: BlockFocus(kind: .general, emphasisLabel: ""),
                    durationWeeks: 4,
                    weeklyTemplates: [BlockWeeklyTemplate(dayName: "Push", focus: "", slots: [])],
                    progressionStrategy: .doubleProgression
                ),
            ],
            defaultSessionsPerWeek: 4,
            preferredWeekdays: [2, 4, 6],
            busyDayPolicy: .skip
        )
        return DynamicProgramState(
            program: program,
            anchorDate: Date(timeIntervalSince1970: 1_700_000_000)
        )
    }
}

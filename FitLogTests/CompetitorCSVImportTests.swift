//
//  CompetitorCSVImportTests.swift
//  FitLogTests
//
//  Fitbod, JEFIT, and Boostcamp CSV import: detection, units, grouping, preview, idempotence.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite("Competitor CSV import", .serialized)
@MainActor
struct CompetitorCSVImportTests {

    // MARK: - RFC 4180

    @Test func readerHandlesBOMCRLFQuotedCommasEscapedQuotesAndBlankLines() throws {
        let csv = "\u{FEFF}Date,Exercise,Note\r\n\"2026-12-18 07:30:52 +0000\",\"Bench, Press\",\"Said \"\"go\"\"\"\r\n\r\n"
        let document = try #require(RFC4180CSVReader.read(Data(csv.utf8)))
        try #require(document.records.count == 2)
        #expect(document.records[0].fields == ["Date", "Exercise", "Note"])
        try #require(document.records[1].fields.count == 3)
        #expect(document.records[1].fields[1] == "Bench, Press")
        #expect(document.records[1].fields[2] == "Said \"go\"")
    }

    @Test func readerKeepsQuotedNewlinesInsideAField() throws {
        let csv = "Date,Note\n2026-12-18,\"Felt strong\nand steady\"\n"
        let document = RFC4180CSVReader.read(csv)
        #expect(document.records.count == 2)
        #expect(document.records[1].fields[1] == "Felt strong\nand steady")
    }

    @Test func readerWarnsOnUnclosedQuoteWithoutCrashing() {
        let csv = "Date,Exercise\n2026-12-18,\"Bench Press"
        let document = RFC4180CSVReader.read(csv)
        #expect(document.records.count == 2)
        #expect(document.warnings.contains { $0.message.contains("Unclosed quoted field") })
    }

    // MARK: - Detection

    @Test func detectsFitbodJEFITAndBoostcampWithoutStealingStrongHevyOrFitLog() throws {
        #expect(DataTransferService.detectCSVSource(in: Data(fitbodCSV().utf8)) == .fitbod)
        #expect(DataTransferService.detectCSVSource(in: Data(jefitSectionedCSV().utf8)) == .jefit)
        #expect(DataTransferService.detectCSVSource(in: Data(jefitFlatCSV().utf8)) == .jefit)
        #expect(DataTransferService.detectCSVSource(in: Data(boostcampCSV().utf8)) == .boostcamp)
        #expect(DataTransferService.detectCSVSource(in: Data(boostcampChromeCSV().utf8)) == .boostcamp)

        let hevy = """
        title,start_time,end_time,exercise_title,set_index,set_type,weight_lbs,reps,rpe
        Push,18 Dec 2026, 07:30,18 Dec 2026, 08:00,Bench Press (Barbell),0,normal,135,8,
        """
        #expect(DataTransferService.detectCSVSource(in: Data(hevy.utf8)) == .hevy)

        let strong = """
        Date,Workout Name,Exercise Name,Set Order,Weight (lbs),Reps,RPE
        2026-12-18 07:30:00,Push,Bench Press (Barbell),1,135,8,8
        """
        #expect(DataTransferService.detectCSVSource(in: Data(strong.utf8)) == .strong)

        let fitlog = """
        type,id,date,workout,exercise,weight,reps,restTime,isWarmup,dropVolume,sessionVolume,sessionDurationSeconds
        set,11111111-1111-1111-1111-111111111111,2026-12-18T08:00:00Z,Push,Bench,135,8,90,0,0,1080,1800
        """
        #expect(DataTransferService.detectCSVSource(in: Data(fitlog.utf8)) == .fitlog)
    }

    @Test func invalidAndAmbiguousCSVSurfacesDetectionState() {
        let garbage = Data("not,a,workout,file\n1,2,3,4".utf8)
        #expect(DataTransferService.detectCSVSource(in: garbage) == nil)
        let detection = DataTransferService.inspectCSVSource(in: garbage)
        #expect(detection.source == nil)
        #expect(detection.candidates.isEmpty)

        do {
            _ = try DataTransferService.importThirdPartyCSV(garbage, library: [])
            Issue.record("Unrecognized CSV should throw")
        } catch {
            #expect(error is DataTransferError)
        }
    }

    // MARK: - Fitbod

    @Test func fitbodParsesKilogramsWarmupsBodyweightAndGroupsByTimestamp() throws {
        let dm = try makeDataManager()
        let summary = try DataTransferService.importThirdPartyCSV(
            Data(fitbodCSV().utf8),
            library: dm.globalExercises
        )
        #expect(summary.source == .fitbod)
        #expect(summary.sessions.count == 2)
        #expect(summary.skippedRows == 1)

        let benchLog = try #require(summary.sessions.flatMap(\.exerciseLogs).first {
            $0.workoutExercise.snapshot?.nameAtTimeOfLog == "Barbell Bench Press"
        })
        #expect(benchLog.loggedSets.contains { $0.setType == .warmup })
        let working = try #require(benchLog.loggedSets.first { $0.setType == .working && $0.reps == 8 })
        #expect(abs(working.weight - (61.23496995 * WeightStoreConversion.poundsPerKilogram)) < 0.05)

        let pull = try #require(summary.sessions.flatMap(\.exerciseLogs).first {
            ($0.workoutExercise.snapshot?.nameAtTimeOfLog ?? "").localizedCaseInsensitiveContains("Pull")
        })
        #expect(pull.loggedSets.contains { $0.weight == 0 && $0.reps == 8 })
    }

    @Test func fitbodPoundHeaderAndQuotedCommaExerciseStayIntact() throws {
        let csv = """
        Date,Exercise,Reps,Weight(lbs),Duration(s),Distance(m),Incline,Resistance,isWarmup,Note,multiplier
        "2026-12-18 07:30:52 +0000","Bench, Press",8,135,0,0,0,0,FALSE,"Pause, 2s",1
        """
        let dm = try makeDataManager()
        let summary = try DataTransferService.importThirdPartyCSV(Data(csv.utf8), library: dm.globalExercises)
        let set = try #require(summary.sessions.first?.exerciseLogs.first?.loggedSets.first)
        #expect(set.weight == 135)
        #expect(set.reps == 8)
        #expect(summary.sessions.first?.exerciseLogs.first?.notes.contains("Pause, 2s") == true)
    }

    @Test func fitbodCardioRowKeepsDurationAndDistance() throws {
        let csv = """
        Date,Exercise,Reps,Weight(kg),Duration(s),Distance(m),Incline,Resistance,isWarmup,Note,multiplier
        2026-12-18 07:30:52 +0000,Walking - Treadmill,0,0,907,1609.344,2,0,FALSE,,0
        """
        let dm = try makeDataManager()
        let summary = try DataTransferService.importThirdPartyCSV(Data(csv.utf8), library: dm.globalExercises)
        let set = try #require(summary.sessions.first?.exerciseLogs.first?.loggedSets.first)
        #expect(set.cardioMetrics?.durationSec == 907)
        #expect(set.cardioMetrics?.distanceM == 1609.344)
        #expect(set.cardioMetrics?.incline == 2)
        #expect(set.setType == .steadyState)
    }

    @Test func fitbodStrengthSetWithDurationStaysStrength() throws {
        let csv = """
        Date,Exercise,Reps,Weight(kg),Duration(s),Distance(m),Incline,Resistance,isWarmup,Note,multiplier
        2026-12-18 07:30:52 +0000,Plank,12,0,45,0,0,0,FALSE,,1
        """
        let dm = try makeDataManager()
        let summary = try DataTransferService.importThirdPartyCSV(Data(csv.utf8), library: dm.globalExercises)
        let set = try #require(summary.sessions.first?.exerciseLogs.first?.loggedSets.first)
        #expect(set.reps == 12)
        #expect(set.cardioMetrics == nil)
        #expect(set.isCardioEntry == false)
        #expect(set.setType == .working)
    }

    // MARK: - JEFIT

    @Test func jefitSectionedUnpacksLogsJoinsSessionsAndConvertsKilograms() throws {
        let dm = try makeDataManager()
        let summary = try DataTransferService.importThirdPartyCSV(
            Data(jefitSectionedCSV().utf8),
            library: dm.globalExercises,
            strongPlainWeightUnit: .kilograms
        )
        #expect(summary.source == .jefit)
        #expect(summary.sessions.count == 2)
        let first = try #require(summary.sessions.first)
        #expect(first.exerciseLogs.flatMap(\.loggedSets).count == 5)
        let benchSets = first.exerciseLogs.flatMap(\.loggedSets)
        #expect(benchSets.contains { abs($0.weight - (100 * WeightStoreConversion.poundsPerKilogram)) < 0.01 && $0.reps == 5 })
        #expect(benchSets.contains { $0.weight == 0 && $0.reps == 8 })
        let end = try #require(first.endTime)
        #expect(end.timeIntervalSince(first.startTime) == 3600)
    }

    @Test func jefitSectionedHonorsWeightUnitColumnAndMalformedTokens() throws {
        let csv = """
        ### WORKOUT SESSIONS ###
        _id,mydate,starttime,total_time
        1,2026-12-18,1797571800,1800
        ###########################

        ### EXERCISE LOGS ###
        belongsession,ename,logs,weight_unit,mydate
        1,"Barbell Bench Press","135x10,badtoken,135x8",lb,2026-12-18
        ###########################
        """
        let dm = try makeDataManager()
        let preview = try CompetitorCSVImportService.preview(
            data: Data(csv.utf8),
            library: dm.globalExercises,
            existingSessionKeys: [],
            defaultUnit: .kilograms
        )
        #expect(preview.source == .jefit)
        #expect(preview.needsWeightUnitChoice == false)
        #expect(preview.warnings.contains { $0.message.contains("Malformed set token") })
        let sets = preview.summary.sessions.flatMap(\.exerciseLogs).flatMap(\.loggedSets)
        #expect(sets.map(\.weight) == [135, 135])
        #expect(sets.map(\.reps) == [10, 8])
    }

    @Test func jefitFlatTabularParsesUnitNoteAndBodyweight() throws {
        let dm = try makeDataManager()
        let summary = try DataTransferService.importThirdPartyCSV(
            Data(jefitFlatCSV().utf8),
            library: dm.globalExercises,
            strongPlainWeightUnit: .pounds
        )
        #expect(summary.source == .jefit)
        #expect(summary.sessions.count == 1)
        let sets = summary.sessions[0].exerciseLogs.flatMap(\.loggedSets)
        #expect(sets.contains { abs($0.weight - (80 * WeightStoreConversion.poundsPerKilogram)) < 0.01 && $0.reps == 6 })
        #expect(sets.contains { $0.weight == 0 && $0.reps == 12 })
        let notes = summary.sessions[0].exerciseLogs.compactMap(\.notes).joined()
        #expect(notes.contains("Paused"))
    }

    @Test func jefitUnpackLogsAcceptsSpacedAndUnicodeSeparators() {
        let unpacked = JEFITCSVParser.unpackLogs("135x10, 102.5 x 8, 0×12")
        #expect(unpacked.sets.map(\.reps) == [10, 8, 12])
        #expect(unpacked.sets.map(\.weight) == [135, 102.5, 0])
        #expect(unpacked.warnings.isEmpty)
    }

    // MARK: - Boostcamp

    @Test func boostcampParsesProgramRIRUnitsAndGroupsWorkouts() throws {
        let dm = try makeDataManager()
        let summary = try DataTransferService.importThirdPartyCSV(
            Data(boostcampCSV().utf8),
            library: dm.globalExercises
        )
        #expect(summary.source == .boostcamp)
        #expect(summary.sessions.count == 2)
        #expect(Set(summary.sessions.map(\.workout.name)).contains("Bullmastiff · Week 1 Day 1"))
        let sets = summary.sessions.flatMap(\.exerciseLogs).flatMap(\.loggedSets)
        #expect(sets.contains { $0.weight == 225 && $0.reps == 5 && $0.rpe == 8 })
        #expect(sets.contains { abs($0.weight - (100 * WeightStoreConversion.poundsPerKilogram)) < 0.01 })
        #expect(summary.skippedRows == 1)
    }

    @Test func boostcampChromeExtensionHeadersImport() throws {
        let dm = try makeDataManager()
        let summary = try DataTransferService.importThirdPartyCSV(
            Data(boostcampChromeCSV().utf8),
            library: dm.globalExercises
        )
        #expect(summary.source == .boostcamp)
        #expect(summary.sessions.count == 1)
        #expect(summary.sessions.first?.workout.name == "Bullmastiff · Week 1 Day 1")
        let set = try #require(summary.sessions.first?.exerciseLogs.first?.loggedSets.first)
        #expect(set.weight == 135)
        #expect(set.reps == 8)
    }

    // MARK: - Dates, preview, duplicates

    @Test func multiFormatDatesParseForEachCompetitor() throws {
        #expect(CompetitorCSVDateParser.parse("2026-12-18 07:30:52 +0000") != nil)
        #expect(CompetitorCSVDateParser.parse("2026-12-18") != nil)
        #expect(CompetitorCSVDateParser.parse("12/18/2026") != nil)
        #expect(CompetitorCSVDateParser.parse("18/12/2026") != nil)
        #expect(CompetitorCSVDateParser.parse("1797571800") != nil)
        #expect(CompetitorCSVDateParser.parse("not-a-date") == nil)

        let us = Locale(identifier: "en_US")
        let gb = Locale(identifier: "en_GB")
        let usAmbiguous = try #require(CompetitorCSVDateParser.parse("08/12/2026", locale: us))
        let gbAmbiguous = try #require(CompetitorCSVDateParser.parse("08/12/2026", locale: gb))
        #expect(Calendar.current.component(.month, from: usAmbiguous) == 8)
        #expect(Calendar.current.component(.day, from: usAmbiguous) == 12)
        #expect(Calendar.current.component(.month, from: gbAmbiguous) == 12)
        #expect(Calendar.current.component(.day, from: gbAmbiguous) == 8)
        let dayFirst = try #require(CompetitorCSVDateParser.parse("18/12/2026", locale: us))
        #expect(Calendar.current.component(.month, from: dayFirst) == 12)
        #expect(Calendar.current.component(.day, from: dayFirst) == 18)
        #expect(CompetitorCSVDateParser.parse("02/31/2026", locale: us) == nil)
        #expect(CompetitorCSVDateParser.parse("12/18/2026 25:00", locale: us) == nil)
    }

    @Test func dateOnlyJEFITRowsSplitWhenAnExerciseRepeats() throws {
        let csv = """
        date,ename,weight,reps,unit,note
        2026-12-18,Barbell Bench Press,135,8,lb,
        2026-12-18,Barbell Squat,185,5,lb,
        2026-12-18,Barbell Bench Press,155,5,lb,
        """
        let dm = try makeDataManager()
        let summary = try DataTransferService.importThirdPartyCSV(Data(csv.utf8), library: dm.globalExercises)
        #expect(summary.sessions.count == 2)
    }

    @Test func consecutiveJEFITSetsOfTheSameExerciseStayInOneSession() throws {
        let csv = """
        date,ename,weight,reps,unit,note
        2026-12-18,Barbell Bench Press,135,8,lb,
        2026-12-18,Barbell Bench Press,135,8,lb,
        2026-12-18,Barbell Bench Press,135,6,lb,
        """
        let dm = try makeDataManager()
        let summary = try DataTransferService.importThirdPartyCSV(Data(csv.utf8), library: dm.globalExercises)
        #expect(summary.sessions.count == 1)
        #expect(summary.sessions.first?.exerciseLogs.first?.loggedSets.count == 3)
    }

    @Test func ambiguousBoostcampStrongFileFallsBackToAParsableSource() throws {
        let csv = """
        Date,Workout Name,Exercise Name,Set Order,Weight,Weight Unit,Reps,RPE,Notes,RIR
        18/12/2026,Push,Barbell Bench Press,1,135,lb,8,8,Top set,2
        """
        let detection = DataTransferService.inspectCSVSource(in: Data(csv.utf8))
        #expect(detection.isAmbiguous)
        let dm = try makeDataManager()
        let preview = try CompetitorCSVImportService.preview(
            data: Data(csv.utf8),
            library: dm.globalExercises,
            existingSessionKeys: [],
            defaultUnit: .pounds
        )
        #expect(preview.summary.sessions.count == 1)
        let set = try #require(preview.summary.sessions.first?.exerciseLogs.first?.loggedSets.first)
        #expect(set.weight == 135)
        #expect(set.reps == 8)
    }

    @Test func previewCountsDuplicatesSetsAndWarnings() throws {
        let dm = try makeDataManager()
        let data = Data(fitbodCSV().utf8)
        let first = try CompetitorCSVImportService.preview(
            data: data,
            library: dm.globalExercises,
            existingSessionKeys: [],
            defaultUnit: .pounds
        )
        #expect(first.source == .fitbod)
        #expect(first.workoutsToImport == 2)
        #expect(first.totalSets > 0)
        #expect(first.duplicateWorkoutsSkipped == 0)
        #expect(first.warnings.contains { $0.message.contains("Unrecognized date") || $0.rowNumber != nil } || first.summary.skippedRows >= 1)

        _ = try dm.dataTransferService.importData(data, format: .csv, sourceOverride: .fitbod)
        let keys = Set(dm.completedSessions.map {
            DataTransferService.importedSessionIdentity(start: $0.startTime, workoutName: $0.workout.name)
        })
        let second = try CompetitorCSVImportService.preview(
            data: data,
            library: dm.globalExercises,
            existingSessionKeys: keys,
            defaultUnit: .pounds
        )
        #expect(second.duplicateWorkoutsSkipped == first.summary.sessions.count)
        #expect(second.workoutsToImport == 0)
        #expect(second.canImport == false)
    }

    @Test func reimportingCompetitorFilesDoesNotDuplicateSessions() throws {
        let dm = try makeDataManager()
        for csv in [fitbodCSV(), jefitSectionedCSV(), jefitFlatCSV(), boostcampCSV()] {
            let before = dm.completedSessions.count
            _ = try dm.dataTransferService.importData(Data(csv.utf8), format: .csv)
            let afterFirst = dm.completedSessions.count
            #expect(afterFirst > before)
            _ = try dm.dataTransferService.importData(Data(csv.utf8), format: .csv)
            #expect(dm.completedSessions.count == afterFirst)
        }
    }

    @Test func previewPresentationLocksRobinhoodStatsCopy() throws {
        let dm = try makeDataManager()
        let preview = try CompetitorCSVImportService.preview(
            data: Data(boostcampCSV().utf8),
            library: dm.globalExercises,
            existingSessionKeys: [],
            defaultUnit: .pounds
        )
        let presentation = CompetitorCSVImportPreviewPresentation(preview: preview)
        #expect(presentation.sourceName == "Boostcamp")
        #expect(presentation.title == "Import from Boostcamp")
        #expect(presentation.workoutsToImportLabel.contains("workout"))
        #expect(presentation.totalSetsLabel.contains("set"))
        #expect(presentation.matchedLabel.contains("matched"))
        #expect(presentation.newExercisesLabel.contains("new"))
        #expect(DataImportPresentation.previewImportAction == "Import")
        #expect(DataImportPresentation.importSectionCaption.contains("Fitbod"))
        #expect(DataImportPresentation.importSectionCaption.contains("JEFIT"))
        #expect(DataImportPresentation.importSectionCaption.contains("Boostcamp"))
    }

    @Test func couplingGuardrailBaselineStillHolds() throws {
        let testsDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let root = testsDir.deletingLastPathComponent()
        let appDir = root.appending(path: "FitLog")
        let fixtureURL = testsDir.appending(path: "Fixtures/datamanager-coupling-baseline.json")
        // Xcode Cloud can run tests without the source checkout beside #filePath.
        guard FileManager.default.fileExists(atPath: appDir.path),
              FileManager.default.fileExists(atPath: fixtureURL.path) else {
            return
        }
        let baseline = try JSONDecoder().decode(CouplingBaseline.self, from: Data(contentsOf: fixtureURL))
        let measured = try CouplingScanner.scan(appDir: appDir)
        #expect(measured.environmentDataManagerFiles <= baseline.environmentDataManagerFiles)
        #expect(measured.filesMentioningDataManager <= baseline.filesMentioningDataManager)
        #expect(measured.dataManagerOccurrencesOutside <= baseline.dataManagerOccurrencesOutside)
        #expect(measured.leakedStoreRefsOutside <= baseline.leakedStoreRefsOutside)
    }

    // MARK: - Fixtures

    private func fitbodCSV() -> String {
        """
        Date,Exercise,Reps,Weight(kg),Duration(s),Distance(m),Incline,Resistance,isWarmup,Note,multiplier
        2026-12-18 12:30:52 +0000,Barbell Bench Press,10,40.8233133,0,0,0,0,TRUE,Warm-up,1
        2026-12-18 12:30:52 +0000,Barbell Bench Press,8,61.23496995,0,0,0,0,FALSE,,1
        2026-12-18 12:30:52 +0000,Pull Up,8,0,0,0,0,0,FALSE,Bodyweight,1
        2026-12-19 18:00:00 +0000,Barbell Squat,5,83.91458845,0,0,0,0,FALSE,,1
        not-a-date,Broken Lift,5,60,0,0,0,0,FALSE,,1
        """
    }

    private func jefitSectionedCSV() -> String {
        """
        ### WORKOUT SESSIONS ###
        _id,mydate,starttime,starttimie,total_time
        1,2026-12-18,1797571800,,3600
        2,2026-12-19,1797658200,,2700
        ###########################

        ### EXERCISE LOGS ###
        belongsession,ename,logs
        1,"Barbell Bench Press","100x5,100x5,102.5x3"
        1,"Pull Up","0x8,0x8"
        2,"Barbell Squat","120x5,120x5"
        ###########################
        """
    }

    private func jefitFlatCSV() -> String {
        """
        date,ename,weight,reps,unit,note
        2026-12-18,Barbell Bench Press,80,6,kg,Paused
        2026-12-18,Pull Up,0,12,kg,Bodyweight
        """
    }

    private func boostcampCSV() -> String {
        """
        Workout Date,Program,Workout Name,Exercise Name,Set Order,Weight,Weight Unit,Reps,RPE,RIR,Notes
        2026-12-18,Bullmastiff,Week 1 Day 1,Barbell Bench Press,1,225,lb,5,8,,Top set
        2026-12-18,Bullmastiff,Week 1 Day 1,Barbell Bench Press,2,205,lb,5,,2,Back-off
        2026-12-19,Bullmastiff,Week 1 Day 2,Barbell Squat,1,100,kg,5,7,,
        2026-12-19,Bullmastiff,Week 1 Day 2,Barbell Squat,2,heavy,kg,5,7,,
        """
    }

    private func boostcampChromeCSV() -> String {
        """
        workout,date,week,day,exercise,set,weight,unit,reps
        Bullmastiff,12/18/26,Week 1,Day 1,Barbell Bench Press,1,135,lb,8
        """
    }

    private func makeDataManager() throws -> DataManager {
        let schema = Schema(FitLogSchemaV6.models)
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        return DataManager(modelContainer: container)
    }
}

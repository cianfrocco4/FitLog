//
//  DataImportPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct DataImportPresentationTests {

    @Test func importCopyDistinguishesMergeFromFullRestore() {
        let caption = DataImportPresentation.importSectionCaption
        #expect(caption.contains("Hevy"))
        #expect(caption.contains("Strong"))
        #expect(caption.contains("Fitbod"))
        #expect(caption.contains("JEFIT"))
        #expect(caption.contains("Boostcamp"))
        #expect(caption.contains("merge"))
        #expect(caption.contains("Existing workouts, programs, and settings stay in place"))
        #expect(caption.contains("replace"))

        let hevyMerge = DataImportPresentation.mergeConfirmMessage(source: .hevy)
        #expect(hevyMerge.contains("Hevy"))
        #expect(hevyMerge.contains("merges imported workout history"))
        #expect(hevyMerge.contains("without deleting existing workouts, programs, or settings"))
        #expect(hevyMerge.contains("replaces") == false)

        let strongMerge = DataImportPresentation.mergeConfirmMessage(source: .strong)
        #expect(strongMerge.contains("Strong"))
        #expect(strongMerge.contains("without deleting existing workouts, programs, or settings"))

        let restore = DataImportPresentation.restoreConfirmMessage
        #expect(restore.contains("full restore"))
        #expect(restore.contains("replaces"))
        #expect(DataImportPresentation.restoreConfirmTitle.contains("Replace all data"))
        #expect(DataImportPresentation.mergeConfirmTitle.contains("Merge"))
    }

    @Test func thirdPartyDetectionIgnoresFitLogCSVAndJSON() throws {
        let hevy = """
        title,start_time,end_time,exercise_title,set_index,set_type,weight_lbs,reps,rpe
        Push,18 Dec 2026, 07:30,18 Dec 2026, 08:00,Bench Press (Barbell),0,normal,135,8,
        """
        #expect(DataImportPresentation.thirdPartySource(in: Data(hevy.utf8), format: .csv) == .hevy)
        #expect(DataImportPresentation.isThirdPartyCSV(Data(hevy.utf8), format: .csv))

        let strong = """
        Date,Workout Name,Exercise Name,Set Order,Weight (lbs),Reps,RPE
        2026-12-18 07:30:00,Push,Bench Press (Barbell),1,135,8,8
        """
        #expect(DataImportPresentation.thirdPartySource(in: Data(strong.utf8), format: .csv) == .strong)

        let snapshot = fitLogSnapshot()
        let exported = try DataTransferService.makeExportData(format: .csv, snapshot: snapshot)
        #expect(DataImportPresentation.thirdPartySource(in: exported, format: .csv) == nil)
        #expect(DataImportPresentation.isThirdPartyCSV(exported, format: .csv) == false)
        #expect(DataImportPresentation.thirdPartySource(in: Data("{}".utf8), format: .json) == nil)
    }

    @Test func summaryPresentationShowsCountsSkippedRowsAndDateRange() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let locale = Locale(identifier: "en_US")
        let start = Date(timeIntervalSince1970: 1_766_044_800) // 2025-12-18 08:00 UTC
        let end = Date(timeIntervalSince1970: 1_766_131_200) // 2025-12-19 08:00 UTC

        let summary = ThirdPartyCSVImportSummary(
            source: .hevy,
            sessions: [placeholderSession(), placeholderSession()],
            linked: 4,
            custom: 1,
            skippedRows: 3,
            unmatchedExerciseNames: ["Zercher Carry Special"],
            dateRange: start...end
        )
        let presentation = ThirdPartyCSVImportSummaryPresentation(
            summary: summary,
            locale: locale,
            calendar: calendar
        )

        #expect(presentation.source == .hevy)
        #expect(presentation.sourceName == "Hevy")
        #expect(presentation.title == "Imported from Hevy")
        #expect(presentation.sessionCount == 2)
        #expect(presentation.sessionCountLabel == "2 sessions")
        #expect(presentation.linked == 4)
        #expect(presentation.linkedLabel == "4 linked exercises")
        #expect(presentation.custom == 1)
        #expect(presentation.customLabel == "1 custom exercise")
        #expect(presentation.skippedRows == 3)
        #expect(presentation.showsSkippedRows)
        #expect(presentation.skippedRowsLabel == "3 skipped rows")
        let rangeText = presentation.dateRangeText
        #expect(rangeText != nil)
        #expect(rangeText?.contains("–") == true)
    }

    @Test func summaryHidesSkippedRowsWhenZeroAndFormatsASingleDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let locale = Locale(identifier: "en_US")
        let day = Date(timeIntervalSince1970: 1_766_044_800)

        let summary = ThirdPartyCSVImportSummary(
            source: .strong,
            sessions: [placeholderSession()],
            linked: 1,
            custom: 0,
            skippedRows: 0,
            unmatchedExerciseNames: [],
            dateRange: day...day
        )
        let presentation = ThirdPartyCSVImportSummaryPresentation(
            summary: summary,
            locale: locale,
            calendar: calendar
        )

        #expect(presentation.sourceName == "Strong")
        #expect(presentation.sessionCountLabel == "1 session")
        #expect(presentation.linkedLabel == "1 linked exercise")
        #expect(presentation.customLabel == "0 custom exercises")
        #expect(presentation.showsSkippedRows == false)
        let rangeText = presentation.dateRangeText
        #expect(rangeText != nil)
        #expect(rangeText?.contains("–") == false)
        #expect(DataImportPresentation.formattedDateRange(nil, locale: locale, calendar: calendar) == nil)
    }

    private func placeholderSession() -> WorkoutSession {
        WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push", exercises: []),
            startTime: Date(timeIntervalSince1970: 1_766_044_800),
            endTime: Date(timeIntervalSince1970: 1_766_048_400),
            exerciseLogs: []
        )
    }

    private func fitLogSnapshot() -> BackupSnapshot {
        BackupSnapshot(
            schemaVersion: currentSchemaVersion,
            exercises: [],
            workouts: [],
            sessions: [],
            program: TrainingProgramState.empty(anchorDayKey: "2026-06-01"),
            displayNames: [:]
        )
    }
}

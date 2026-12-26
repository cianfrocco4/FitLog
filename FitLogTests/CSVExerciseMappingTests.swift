//
//  CSVExerciseMappingTests.swift
//  FitLogTests
//
//  Pre-commit CSV exercise mapping, remap memory, and import summary names
//  for Fitbod, JEFIT, Boostcamp, Hevy, and Strong.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite("CSV exercise mapping", .serialized)
@MainActor
struct CSVExerciseMappingTests {

    @Test(arguments: CSVWorkoutLogSource.mappingFixtures)
    func previewGroupsImportedNamesAsMatchedSuggestedOrUnmatched(source: CSVWorkoutLogSource) throws {
        let dm = try makeDataManager()
        let store = isolatedStore()
        let preview = try makePreview(for: source, library: dm.globalExercises, store: store)

        #expect(preview.source == source)
        #expect(!preview.mappingRows.isEmpty)
        #expect(Set(preview.mappingRows.map(\.importedNameKey)).count == preview.mappingRows.count)
        #expect(preview.mappingRows.allSatisfy { CSVExerciseMatchGroup.allCases.contains($0.group) })

        let grouped = preview.mappingRows.map(\.importedName)
        #expect(Set(grouped) == Set(preview.summary.importedExerciseNames))

        let presentation = CompetitorCSVImportPreviewPresentation(preview: preview)
        #expect(presentation.showsMapping)
        #expect(
            presentation.matchedMappingRows.count
                + presentation.suggestedMappingRows.count
                + presentation.unmatchedMappingRows.count
                == preview.mappingRows.count
        )

        #expect(preview.mappingRows.contains { $0.group == .matched || $0.group == .suggested })
        #expect(dm.completedSessions.isEmpty)
        #expect(store.allRecords().isEmpty)
    }

    @Test(arguments: CSVWorkoutLogSource.mappingFixtures)
    func remapAndCreateCustomStayInMemoryUntilImport(source: CSVWorkoutLogSource) throws {
        let dm = try makeDataManager()
        let store = isolatedStore()
        let libraryCount = dm.globalExercises.count
        let preview = try makePreview(for: source, library: dm.globalExercises, store: store)
        let unmatched = try #require(preview.mappingRows.first { $0.group == .unmatched })
        let bench = try #require(dm.globalExercises.first { $0.name == "Barbell Bench Press" })

        let remapped = try makePreview(
            for: source,
            library: dm.globalExercises,
            store: store,
            overrides: [
                CSVExerciseMappingOverride(
                    importedName: unmatched.importedName,
                    decision: .link(exerciseID: bench.id, displayName: bench.name)
                )
            ]
        )
        let remappedRow = try #require(remapped.mappingRows.first { $0.importedNameKey == unmatched.importedNameKey })
        #expect(remappedRow.isUserOverride)
        #expect(remappedRow.decision == CSVExerciseMappingDecision.link(exerciseID: bench.id, displayName: bench.name))
        #expect(sessionExerciseNames(remapped.summary).contains("Barbell Bench Press"))
        #expect(remapped.summary.unmatchedExerciseNames.contains(unmatched.importedName) == false)
        #expect(dm.globalExercises.count == libraryCount)
        #expect(dm.completedSessions.isEmpty)
        #expect(store.allRecords().isEmpty)

        let custom = try makePreview(
            for: source,
            library: dm.globalExercises,
            store: store,
            overrides: [
                CSVExerciseMappingOverride(
                    importedName: unmatched.importedName,
                    decision: .createCustom(displayName: "Mapped Custom Carry")
                )
            ]
        )
        #expect(custom.summary.unmatchedExerciseNames.contains("Mapped Custom Carry"))
        #expect(sessionExerciseNames(custom.summary).contains("Mapped Custom Carry"))
        #expect(dm.globalExercises.contains { $0.name == "Mapped Custom Carry" } == false)
        #expect(dm.completedSessions.isEmpty)
        #expect(store.allRecords().isEmpty)
    }

    @Test(arguments: CSVWorkoutLogSource.mappingFixtures)
    func remapMemoryPersistsReusesOverridesAndClearsOnErase(source: CSVWorkoutLogSource) throws {
        let dm = try makeDataManager()
        let store = isolatedStore()
        let first = try makePreview(for: source, library: dm.globalExercises, store: store)
        let unmatched = try #require(first.mappingRows.first { $0.group == .unmatched })
        let bench = try #require(dm.globalExercises.first { $0.name == "Barbell Bench Press" })
        let squat = try #require(dm.globalExercises.first { $0.name == "Back Squat (High Bar)" })

        store.save([
            CSVExerciseRemapRecord(
                importedNameKey: unmatched.importedNameKey,
                importedDisplayName: unmatched.importedName,
                kind: .library,
                libraryExerciseID: bench.id,
                libraryExerciseName: bench.name,
                customDisplayName: nil
            )
        ])

        let remembered = try makePreview(for: source, library: dm.globalExercises, store: store)
        let rememberedRow = try #require(remembered.mappingRows.first { $0.importedNameKey == unmatched.importedNameKey })
        #expect(rememberedRow.group == .matched)
        #expect(rememberedRow.isRemembered)
        #expect(rememberedRow.decision == CSVExerciseMappingDecision.link(exerciseID: bench.id, displayName: bench.name))
        #expect(sessionExerciseNames(remembered.summary).contains("Barbell Bench Press"))

        let overridden = try makePreview(
            for: source,
            library: dm.globalExercises,
            store: store,
            overrides: [
                CSVExerciseMappingOverride(
                    importedName: unmatched.importedName,
                    decision: .link(exerciseID: squat.id, displayName: squat.name)
                )
            ]
        )
        let overriddenRow = try #require(overridden.mappingRows.first { $0.importedNameKey == unmatched.importedNameKey })
        #expect(overriddenRow.isUserOverride)
        #expect(overriddenRow.decision == CSVExerciseMappingDecision.link(exerciseID: squat.id, displayName: squat.name))
        #expect(sessionExerciseNames(overridden.summary).contains("Back Squat (High Bar)"))

        store.clear()
        #expect(store.allRecords().isEmpty)
        let afterClear = try makePreview(for: source, library: dm.globalExercises, store: store)
        let clearedRow = try #require(afterClear.mappingRows.first { $0.importedNameKey == unmatched.importedNameKey })
        #expect(clearedRow.group == .unmatched)
        #expect(clearedRow.isRemembered == false)
    }

    @Test(arguments: CSVWorkoutLogSource.mappingFixtures)
    func importSummaryAndCelebrationUseFinalMappedNames(source: CSVWorkoutLogSource) throws {
        let dm = try makeDataManager()
        let store = isolatedStore()
        dm.dataTransferService.useRemapStore(store)

        let preview = try makePreview(for: source, library: dm.globalExercises, store: store)
        let unmatched = try #require(preview.mappingRows.first { $0.group == .unmatched })
        let bench = try #require(dm.globalExercises.first { $0.name == "Barbell Bench Press" })
        let overrides = [
            CSVExerciseMappingOverride(
                importedName: unmatched.importedName,
                decision: .link(exerciseID: bench.id, displayName: bench.name)
            )
        ]

        let result = try dm.dataTransferService.importData(
            Data(csv(for: source).utf8),
            format: .csv,
            strongPlainWeightUnit: unit(for: source),
            sourceOverride: source,
            mappingOverrides: overrides
        )
        guard case .thirdParty(let summary) = result else {
            Issue.record("Expected a third-party merge for \(source)")
            return
        }

        #expect(sessionExerciseNames(summary).contains("Barbell Bench Press"))
        #expect(summary.unmatchedExerciseNames.contains(unmatched.importedName) == false)
        #expect(summary.custom == 0 || summary.unmatchedExerciseNames.contains("Mapped Custom Carry") == false)
        #expect(dm.globalExercises.contains { $0.id == bench.id })
        #expect(store.record(forImportedName: unmatched.importedName)?.libraryExerciseID == bench.id)
        #expect(dm.completedSessions.isEmpty == false)

        let celebration = PostImportCelebrationPresentation.make(
            summary: summary,
            priorSessions: [],
            displayUnit: .pounds
        )
        #expect(celebration.linkedLabel.contains("linked"))
        if celebration.hasPersonalRecords {
            #expect(celebration.prCallouts.allSatisfy { $0.exerciseName != unmatched.importedName })
        }

        let reused = try makePreview(for: source, library: dm.globalExercises, store: store)
        let reusedRow = try #require(reused.mappingRows.first { $0.importedNameKey == unmatched.importedNameKey })
        #expect(reusedRow.isRemembered)
        #expect(reusedRow.group == .matched)
    }

    @Test func rememberedCustomMappingReusesTheExistingLibraryExercise() throws {
        let dm = try makeDataManager()
        let store = isolatedStore()
        dm.dataTransferService.useRemapStore(store)

        let firstCSV = """
        title,start_time,end_time,exercise_title,set_index,set_type,weight_lbs,reps,rpe
        Push,"18 Dec 2026, 07:30","18 Dec 2026, 08:00",Zercher Carry Special,0,normal,95,6,
        """
        _ = try dm.dataTransferService.importData(
            Data(firstCSV.utf8),
            format: .csv,
            sourceOverride: .hevy
        )
        let created = try #require(dm.globalExercises.first { $0.name == "Zercher Carry Special" })
        let customCount = dm.globalExercises.filter { $0.name == "Zercher Carry Special" }.count
        #expect(customCount == 1)

        let secondCSV = """
        title,start_time,end_time,exercise_title,set_index,set_type,weight_lbs,reps,rpe
        Pull,"19 Dec 2026, 07:30","19 Dec 2026, 08:00",Zercher Carry Special,0,normal,105,5,
        """
        let preview = try CompetitorCSVImportService.preview(
            data: Data(secondCSV.utf8),
            library: dm.globalExercises,
            existingSessionKeys: [],
            defaultUnit: .pounds,
            sourceOverride: .hevy,
            remapStore: store
        )
        let row = try #require(preview.mappingRows.first)
        #expect(row.isRemembered)
        #expect(row.decision == CSVExerciseMappingDecision.link(exerciseID: created.id, displayName: created.name))
        #expect(sessionExerciseIDs(preview.summary) == [created.id])

        _ = try dm.dataTransferService.importData(
            Data(secondCSV.utf8),
            format: .csv,
            sourceOverride: .hevy
        )
        #expect(dm.globalExercises.filter { $0.name == "Zercher Carry Special" }.count == 1)
        let importedIDs = Set(
            dm.completedSessions.flatMap(\.exerciseLogs).compactMap(\.workoutExercise.exerciseId)
        )
        #expect(importedIDs.contains(created.id))
    }

    @Test func customRemapMemorySurvivesUndoLastImport() throws {
        let dm = try makeDataManager()
        let store = isolatedStore()
        dm.dataTransferService.useRemapStore(store)
        let csv = """
        title,start_time,end_time,exercise_title,set_index,set_type,weight_lbs,reps,rpe
        Push,"18 Dec 2026, 07:30","18 Dec 2026, 08:00",Zercher Carry Special,0,normal,95,6,
        """
        _ = try dm.dataTransferService.importData(
            Data(csv.utf8),
            format: .csv,
            sourceOverride: .hevy,
            mappingOverrides: [
                CSVExerciseMappingOverride(
                    importedName: "Zercher Carry Special",
                    decision: .createCustom(displayName: "Mapped Custom Carry")
                )
            ]
        )
        let saved = try #require(store.record(forImportedName: "Zercher Carry Special"))
        #expect(saved.kind == .custom)
        #expect(saved.customDisplayName == "Mapped Custom Carry")

        try dm.dataTransferService.localSnapshots.undoLastImport()
        #expect(dm.globalExercises.contains { $0.name == "Mapped Custom Carry" } == false)

        let preview = try CompetitorCSVImportService.preview(
            data: Data(csv.utf8),
            library: dm.globalExercises,
            existingSessionKeys: [],
            defaultUnit: .pounds,
            sourceOverride: .hevy,
            remapStore: store
        )
        let row = try #require(preview.mappingRows.first)
        #expect(row.isRemembered)
        #expect(row.decision == CSVExerciseMappingDecision.createCustom(displayName: "Mapped Custom Carry"))
        #expect(sessionExerciseNames(preview.summary).contains("Mapped Custom Carry"))
    }

    @Test func cancelingPreviewWritesNeitherHistoryNorRemapMemory() throws {
        let dm = try makeDataManager()
        let store = isolatedStore()
        let preview = try makePreview(for: .hevy, library: dm.globalExercises, store: store)
        #expect(!preview.mappingRows.isEmpty)
        #expect(dm.completedSessions.isEmpty)
        #expect(store.allRecords().isEmpty)
        #expect(dm.globalExercises.filter(\.isCustom).isEmpty)
    }

    @Test func exactLibraryNameIsMatchedAndHevyAliasIsSuggested() throws {
        let dm = try makeDataManager()
        let store = isolatedStore()
        let fitbod = try makePreview(for: .fitbod, library: dm.globalExercises, store: store)
        let bench = try #require(fitbod.mappingRows.first { $0.importedName == "Barbell Bench Press" })
        #expect(bench.group == .matched)

        let hevy = try makePreview(for: .hevy, library: dm.globalExercises, store: store)
        let alias = try #require(hevy.mappingRows.first { $0.importedName == "Bench Press (Barbell)" })
        #expect(alias.group == .suggested)
        #expect(alias.suggestedExerciseName == "Barbell Bench Press")
        #expect(alias.decision == CSVExerciseMappingDecision.link(
            exerciseID: try #require(dm.globalExercises.first { $0.name == "Barbell Bench Press" }).id,
            displayName: "Barbell Bench Press"
        ))
    }

    @Test func fuzzyCandidateStaysSuggestedUntilAccepted() throws {
        let dm = try makeDataManager()
        let store = isolatedStore()
        let csv = """
        title,start_time,end_time,exercise_title,set_index,set_type,weight_lbs,reps,rpe
        Push,"18 Dec 2026, 07:30","18 Dec 2026, 08:00",Barbell Bench Pres,0,normal,135,8,
        """
        let preview = try CompetitorCSVImportService.preview(
            data: Data(csv.utf8),
            library: dm.globalExercises,
            existingSessionKeys: [],
            defaultUnit: .pounds,
            sourceOverride: .hevy,
            remapStore: store
        )
        let row = try #require(preview.mappingRows.first)
        #expect(row.group == .suggested)
        #expect(row.suggestedExerciseName == "Barbell Bench Press")
        #expect(row.canAcceptSuggestion)
        #expect(row.decision.isCustom)

        let accepted = try CompetitorCSVImportService.preview(
            data: Data(csv.utf8),
            library: dm.globalExercises,
            existingSessionKeys: [],
            defaultUnit: .pounds,
            sourceOverride: .hevy,
            mappingOverrides: [
                CSVExerciseMappingOverride(
                    importedName: row.importedName,
                    decision: .link(
                        exerciseID: try #require(row.suggestedExerciseID),
                        displayName: try #require(row.suggestedExerciseName)
                    )
                )
            ],
            remapStore: store
        )
        #expect(accepted.mappingRows.first?.decision.isCustom == false)
        #expect(sessionExerciseNames(accepted.summary).contains("Barbell Bench Press"))
        #expect(store.allRecords().isEmpty)
    }

    // MARK: - Fixtures

    private func makePreview(
        for source: CSVWorkoutLogSource,
        library: [Exercise],
        store: UserDefaultsCSVExerciseRemapStore,
        overrides: [CSVExerciseMappingOverride] = []
    ) throws -> CompetitorCSVImportPreview {
        try CompetitorCSVImportService.preview(
            data: Data(csv(for: source).utf8),
            library: library,
            existingSessionKeys: [],
            defaultUnit: unit(for: source),
            sourceOverride: source,
            mappingOverrides: overrides,
            remapStore: store
        )
    }

    private func csv(for source: CSVWorkoutLogSource) -> String {
        switch source {
        case .fitbod:
            return """
            Date,Exercise,Reps,Weight(kg),Duration(s),Distance(m),Incline,Resistance,isWarmup,Note,multiplier
            2026-12-18 12:30:52 +0000,Barbell Bench Press,8,61.23,0,0,0,0,FALSE,,1
            2026-12-18 12:30:52 +0000,Zercher Carry Special,6,40,0,0,0,0,FALSE,,1
            """
        case .jefit:
            return """
            date,ename,weight,reps,unit,note
            2026-12-18,Barbell Bench Press,80,6,kg,Paused
            2026-12-18,Zercher Carry Special,40,6,kg,
            """
        case .boostcamp:
            return """
            Workout Date,Program,Workout Name,Exercise Name,Set Order,Weight,Weight Unit,Reps,RPE,RIR,Notes
            2026-12-18,Bullmastiff,Week 1 Day 1,Barbell Bench Press,1,225,lb,5,8,,Top set
            2026-12-18,Bullmastiff,Week 1 Day 1,Zercher Carry Special,1,95,lb,6,,,
            """
        case .hevy:
            return """
            title,start_time,end_time,exercise_title,set_index,set_type,weight_lbs,reps,rpe
            Push,"18 Dec 2026, 07:30","18 Dec 2026, 08:00",Bench Press (Barbell),0,normal,135,8,
            Push,"18 Dec 2026, 07:30","18 Dec 2026, 08:00",Zercher Carry Special,0,normal,95,6,
            """
        case .strong:
            return """
            Date,Workout Name,Exercise Name,Set Order,Weight (lbs),Reps,RPE
            2026-12-18 07:30:00,Push,Bench Press (Barbell),1,135,8,8
            2026-12-18 07:30:00,Push,Zercher Carry Special,1,95,6,7
            """
        case .fitlog:
            return ""
        }
    }

    private func unit(for source: CSVWorkoutLogSource) -> WeightDisplayUnit {
        switch source {
        case .jefit, .fitbod:
            return .kilograms
        case .hevy, .strong, .boostcamp, .fitlog:
            return .pounds
        }
    }

    private func sessionExerciseNames(_ summary: ThirdPartyCSVImportSummary) -> [String] {
        summary.sessions.flatMap(\.exerciseLogs).compactMap { $0.workoutExercise.snapshot?.nameAtTimeOfLog }
    }

    private func sessionExerciseIDs(_ summary: ThirdPartyCSVImportSummary) -> [UUID] {
        summary.sessions.flatMap(\.exerciseLogs).compactMap(\.workoutExercise.exerciseId)
    }

    private func isolatedStore() -> UserDefaultsCSVExerciseRemapStore {
        let suite = "fitlog.tests.csv.remap.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return UserDefaultsCSVExerciseRemapStore(defaults: defaults)
    }

    private func makeDataManager() throws -> DataManager {
        let schema = Schema(FitLogSchemaV6.models)
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        return DataManager(modelContainer: container)
    }
}

private extension CSVWorkoutLogSource {
    static let mappingFixtures: [CSVWorkoutLogSource] = [.fitbod, .jefit, .boostcamp, .hevy, .strong]
}

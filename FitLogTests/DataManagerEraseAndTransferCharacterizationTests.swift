//
//  DataManagerEraseAndTransferCharacterizationTests.swift
//  FitLogTests
//
//  Pins eraseAllAppData completeness and JSON import/export round trips.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite(.serialized)
@MainActor
struct DataManagerEraseAndTransferCharacterizationTests {

    @Test func eraseAllAppData_clearsEveryUserDomain_persistedAcrossReload() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        defer { DataManagerTestSupport.resetSharedBodyMetricsDisk() }

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)

        let workoutId = dm.createWorkout(name: "Erase Push")
        let custom = dm.addNewExercise(name: "Erase Custom", description: "", muscles: [.chest])
        dm.setLocalExerciseDisplayName(for: custom.id, customName: "Erase Alias")
        dm.setTrainingCycleWorkoutIds([workoutId])
        dm.setTrainingSessionsPerWeek(5)
        dm.setDynamicProgramState(DataManagerTestSupport.sampleDynamicProgramState())
        #expect(dm.saveSplitPreset(
            name: "Erase Split",
            days: DataManagerTestSupport.sampleSplitDays(),
            sessionsPerWeek: 3,
            preferredWeekdays: [2]
        ))
        dm.appendCompletedSession(
            DataManagerTestSupport.completedSession(
                workout: Workout(id: workoutId, name: "Erase Push", exercises: []),
                startTime: Date(timeIntervalSince1970: 1_800_000_600)
            )
        )
        dm.prStore.replaceAllFromBackup([DataManagerTestSupport.samplePersonalRecord(exerciseId: custom.id)])
        let conversationID = dm.coachChatStore.createConversation(title: "Erase chat")
        #expect(dm.coachChatStore.appendMessage(
            CoachChatMessage(role: .user, text: "Hello"),
            conversationID: conversationID
        ))
        try dm.readinessStore.upsert(
            ReadinessScore(
                id: UUID(),
                dayKey: "2026-12-20",
                computedAt: Date(),
                score: 70,
                band: .good,
                summary: "Ready",
                components: []
            )
        )
        dm.upsertBodyMetric(BodyMetricEntry(id: UUID(), date: Date(), bodyWeightLb: 182))
        try dm.addProgressPhoto(imageData: Data([0xFF, 0xD8, 0xFF]), capturedAt: Date())
        #expect(dm.sessionStore.upsertActiveSession(
            DataManagerTestSupport.inProgressSession(
                workout: Workout(id: workoutId, name: "Erase Push", exercises: []),
                startTime: Date()
            )
        ))

        UserDefaults.standard.set(["favorite-id"], forKey: ExercisePickerPersistence.favoritesKey)
        UserDefaults.standard.set(["recent-id"], forKey: ExercisePickerPersistence.recentKey)
        UserDefaults.standard.set(Data([0x01, 0x02]), forKey: "activeWorkoutSession")
        UserDefaults.standard.set(Data([0x7B, 0x7D]), forKey: FunnelAnalyticsStore.storageKey)

        dm.eraseAllAppData()

        assertErased(dm)
        #expect(UserDefaults.standard.stringArray(forKey: ExercisePickerPersistence.favoritesKey) == nil)
        #expect(UserDefaults.standard.stringArray(forKey: ExercisePickerPersistence.recentKey) == nil)
        #expect(UserDefaults.standard.data(forKey: "activeWorkoutSession") == nil)
        #expect(UserDefaults.standard.object(forKey: FunnelAnalyticsStore.storageKey) == nil)

        let reloaded = DataManager(modelContainer: container)
        assertErased(reloaded)
        #expect(reloaded.readinessStore.load(dayKey: "2026-12-20") == nil)
        #expect(reloaded.sessionStore.loadActiveSession() == nil)
    }

    @Test func eraseAllAppData_createSafetyBackupTrue_writesRotatingBackup() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        _ = dm.createWorkout(name: "Backup Me")

        let directory = DataManagerTestSupport.rotatingBackupDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        guard FileManager.default.fileExists(atPath: directory.path) else {
            // Application Support/Backups is shared with the process; skip only if it cannot be listed.
            return
        }

        let before = DataManagerTestSupport.rotatingBackupFingerprints()
        dm.eraseAllAppData(createSafetyBackup: true)
        let after = DataManagerTestSupport.rotatingBackupFingerprints()

        #expect(!after.isEmpty)
        #expect(after.count <= 7)
        // `rotateBackup()` names files by second, so erase can overwrite the init backup.
        #expect(before != after)
        #expect(
            DataManagerTestSupport.decodeRotatingBackups().contains { snapshot in
                snapshot.workouts.contains { $0.name == "Backup Me" }
            }
        )
    }

    @Test func backupSnapshot_encodeDecode_overwrite_roundTrips() throws {
        let sourceContainer = try DataManagerTestSupport.inMemoryContainer()
        let dm1 = DataManagerTestSupport.makeManager(container: sourceContainer)
        try seedTransferState(dm1)

        let encoded = try JSONEncoder().encode(dm1.backupSnapshot())
        let decoded = try DataTransferService.importSnapshot(from: encoded, format: .json)

        let destinationContainer = try DataManagerTestSupport.inMemoryContainer()
        let dm2 = DataManagerTestSupport.makeManager(container: destinationContainer)
        dm2.overwriteWithImportedSnapshot(decoded)
        assertTransferState(dm2, matching: dm1)

        let reloaded = DataManager(modelContainer: destinationContainer)
        assertTransferState(reloaded, matching: dm1)
    }

    @Test func exportArchivePayload_roundTrips() throws {
        let sourceContainer = try DataManagerTestSupport.inMemoryContainer()
        let dm1 = DataManagerTestSupport.makeManager(container: sourceContainer)
        try seedTransferState(dm1)

        let payload = try DataTransferService.makeExportData(format: .json, snapshot: dm1.backupSnapshot())
        let decodedPayload = try DataTransferService.importSnapshot(from: payload, format: .json)
        let decodedRaw = try DataTransferService.importSnapshot(
            from: try JSONEncoder().encode(dm1.backupSnapshot()),
            format: .json
        )

        #expect(decodedPayload.workouts.map(\.id) == dm1.userWorkouts.map(\.id))
        #expect(decodedRaw.workouts.map(\.id) == dm1.userWorkouts.map(\.id))
        #expect(decodedPayload.sessions.map(\.id) == dm1.completedSessions.map(\.id))
        #expect(decodedPayload.splitPresets.map(\.name) == dm1.backupSnapshot().splitPresets.map(\.name))
        #expect(decodedPayload.personalRecords.map(\.prId) == dm1.backupSnapshot().personalRecords.map(\.prId))

        let destinationContainer = try DataManagerTestSupport.inMemoryContainer()
        let dm2 = DataManagerTestSupport.makeManager(container: destinationContainer)
        dm2.overwriteWithImportedSnapshot(decodedPayload)
        assertTransferState(dm2, matching: dm1)
    }

    @Test func dataTransferServiceClient_exportImport_usesAttachedDataManager() throws {
        let sourceContainer = try DataManagerTestSupport.inMemoryContainer()
        let dm1 = DataManagerTestSupport.makeManager(container: sourceContainer)
        try seedTransferState(dm1)

        let archive = try dm1.dataTransferService.makeArchiveData()

        let destinationContainer = try DataManagerTestSupport.inMemoryContainer()
        let dm2 = DataManagerTestSupport.makeManager(container: destinationContainer)
        try dm2.dataTransferService.importArchiveData(archive)
        assertTransferState(dm2, matching: dm1)
    }

    @Test func overwriteWithImportedSnapshot_withoutDynamicProgram_clearsExistingDynamicProgram() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        dm.setDynamicProgramState(DataManagerTestSupport.sampleDynamicProgramState())
        #expect(dm.dynamicProgramState != nil)

        var snapshot = dm.backupSnapshot()
        snapshot = BackupSnapshot(
            schemaVersion: snapshot.schemaVersion,
            exercises: snapshot.exercises,
            workouts: snapshot.workouts,
            sessions: snapshot.sessions,
            program: snapshot.program,
            displayNames: Dictionary(uniqueKeysWithValues: snapshot.displayNames.compactMap { key, value in
                guard let id = UUID(uuidString: key) else { return nil }
                return (id, value)
            }),
            dynamicProgram: nil,
            splitPresets: snapshot.splitPresets,
            personalRecords: snapshot.personalRecords
        )

        dm.overwriteWithImportedSnapshot(snapshot)
        #expect(dm.dynamicProgramState == nil)
        #expect(dm.dynamicProgramStore.loadActiveState() == nil)

        let reloaded = DataManager(modelContainer: container)
        #expect(reloaded.dynamicProgramState == nil)
    }

    @Test func backupSnapshot_omitsCoachReadinessBodyMetricsAndPhotos() throws {
        DataManagerTestSupport.resetSharedBodyMetricsDisk()
        defer { DataManagerTestSupport.resetSharedBodyMetricsDisk() }

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let conversationID = dm.coachChatStore.createConversation(title: "Not in backup")
        #expect(dm.coachChatStore.appendMessage(
            CoachChatMessage(role: .user, text: "Stay local"),
            conversationID: conversationID
        ))
        try dm.readinessStore.upsert(
            ReadinessScore(
                id: UUID(),
                dayKey: "2026-12-19",
                computedAt: Date(),
                score: 64,
                band: .good,
                summary: "Local only",
                components: []
            )
        )
        dm.upsertBodyMetric(BodyMetricEntry(id: UUID(), date: Date(), bodyWeightLb: 183))
        try dm.addProgressPhoto(imageData: Data([0xFF, 0xD8, 0xFF]), capturedAt: Date())

        let data = try JSONEncoder().encode(dm.backupSnapshot())
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        #expect(object?["coachConversations"] == nil)
        #expect(object?["coachChats"] == nil)
        #expect(object?["readiness"] == nil)
        #expect(object?["readinessSnapshots"] == nil)
        #expect(object?["bodyMetrics"] == nil)
        #expect(object?["bodyMetricEntries"] == nil)
        #expect(object?["progressPhotos"] == nil)
        #expect(object?["progressPhotoRecords"] == nil)

        let destination = try DataManagerTestSupport.inMemoryContainer()
        let dm2 = DataManagerTestSupport.makeManager(container: destination)
        dm2.overwriteWithImportedSnapshot(try DataTransferService.importSnapshot(from: data, format: .json))
        #expect(dm2.coachChatStore.loadConversations().isEmpty)
        #expect(dm2.readinessStore.load(dayKey: "2026-12-19") == nil)
        // Body metrics are file-backed and shared; import does not write them from BackupSnapshot.
        #expect(dm.backupSnapshot().workouts.map(\.id) == dm2.userWorkouts.map(\.id))
    }

    // MARK: - Helpers

    private func seedTransferState(_ dm: DataManager) throws {
        let workoutId = dm.createWorkout(name: "Transfer Push")
        let custom = dm.addNewExercise(name: "Transfer Lift", description: "", muscles: [.chest])
        dm.setLocalExerciseDisplayName(for: custom.id, customName: "Transfer Alias")
        dm.setTrainingCycleWorkoutIds([workoutId])
        dm.setTrainingSessionsPerWeek(4)
        dm.setDynamicProgramState(DataManagerTestSupport.sampleDynamicProgramState(name: "Transfer Program"))
        #expect(dm.saveSplitPreset(
            name: "Transfer Split",
            days: DataManagerTestSupport.sampleSplitDays(),
            sessionsPerWeek: 3,
            preferredWeekdays: [2, 5]
        ))
        dm.appendCompletedSession(
            DataManagerTestSupport.completedSession(
                workout: Workout(id: workoutId, name: "Transfer Push", exercises: []),
                startTime: Date(timeIntervalSince1970: 1_800_000_700)
            )
        )
        dm.prStore.replaceAllFromBackup([DataManagerTestSupport.samplePersonalRecord(exerciseId: custom.id)])
    }

    private func assertTransferState(_ actual: DataManager, matching expected: DataManager) {
        #expect(actual.userWorkouts.map(\.id) == expected.userWorkouts.map(\.id))
        #expect(actual.userWorkouts.map(\.name) == expected.userWorkouts.map(\.name))
        #expect(actual.completedSessions.map(\.id) == expected.completedSessions.map(\.id))
        #expect(actual.trainingProgram.cycleEntries == expected.trainingProgram.cycleEntries)
        #expect(actual.trainingProgram.sessionsPerWeek == expected.trainingProgram.sessionsPerWeek)
        #expect(actual.dynamicProgramState?.program.id == expected.dynamicProgramState?.program.id)
        #expect(actual.dynamicProgramState?.program.name == expected.dynamicProgramState?.program.name)
        #expect(Set(actual.globalExercises.map(\.id)).isSuperset(of: Set(expected.globalExercises.filter(\.isCustom).map(\.id))))
        for exercise in expected.globalExercises where expected.hasLocalDisplayName(for: exercise.id) {
            #expect(actual.hasLocalDisplayName(for: exercise.id))
            if let match = actual.globalExercises.first(where: { $0.id == exercise.id }) {
                #expect(actual.resolvedDisplayName(for: match) == expected.resolvedDisplayName(for: exercise))
            }
        }
        #expect(actual.splitPresetStore.loadPresets().map(\.name) == expected.splitPresetStore.loadPresets().map(\.name))
        #expect(Set(actual.prStore.loadAllForBackup().map(\.prId)) == Set(expected.prStore.loadAllForBackup().map(\.prId)))
    }

    private func assertErased(_ dm: DataManager) {
        #expect(dm.userWorkouts.isEmpty)
        #expect(dm.completedSessions.isEmpty)
        #expect(dm.globalExercises.contains(where: \.isCustom) == false)
        #expect(!dm.globalExercises.isEmpty)
        #expect(dm.trainingProgram.cycleEntries.isEmpty)
        #expect(dm.dynamicProgramState == nil)
        #expect(dm.splitPresetStore.loadPresets().isEmpty)
        #expect(dm.prStore.loadAllForBackup().isEmpty)
        #expect(dm.coachChatStore.loadConversations().isEmpty)
        #expect(dm.bodyMetricEntries.isEmpty)
        #expect(dm.progressPhotoRecords.isEmpty)
        #expect(dm.sessionStore.loadActiveSession() == nil)
        for exercise in dm.globalExercises {
            #expect(!dm.hasLocalDisplayName(for: exercise.id))
        }
    }
}

//
//  EraseAllAppDataTests.swift
//  FitLogTests
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite(.serialized)
struct EraseAllAppDataTests {

    @Test @MainActor func eraseAllAppData_removesCoachAndReadiness() throws {
        let container = try makeInMemoryContainer()
        let dm = DataManager(modelContainer: container)

        let conversationID = dm.coachChatStore.createConversation(title: "Erase me")
        #expect(dm.coachChatStore.appendMessage(
            CoachChatMessage(role: .user, text: "Hello coach"),
            conversationID: conversationID
        ))

        let score = ReadinessScore(
            id: UUID(),
            dayKey: "2026-07-26",
            computedAt: Date(),
            score: 72,
            band: .good,
            summary: "Good day",
            components: []
        )
        try dm.readinessStore.upsert(score)
        #expect(dm.readinessStore.load(dayKey: "2026-07-26")?.score == 72)
        #expect(!dm.coachChatStore.loadConversations().isEmpty)

        UserDefaults.standard.set(Data([0x01, 0x02]), forKey: "activeWorkoutSession")
        UserDefaults.standard.set(["favorite-id"], forKey: ExercisePickerPersistence.favoritesKey)
        UserDefaults.standard.set(Data([0x7B, 0x7D]), forKey: FunnelAnalyticsStore.storageKey)
        UserDefaultsWeeklyRecapStore().markDismissed(weekKey: "2026-W52")
        UserDefaultsCSVExerciseRemapStore().save([
            CSVExerciseRemapRecord(
                importedNameKey: "zercher carry special",
                importedDisplayName: "Zercher Carry Special",
                kind: .custom,
                libraryExerciseID: nil,
                libraryExerciseName: nil,
                customDisplayName: "Zercher Carry Special"
            )
        ])
        dm.eraseAllAppData()

        #expect(dm.coachChatStore.loadConversations().isEmpty)
        #expect(dm.readinessStore.load(dayKey: "2026-07-26") == nil)
        #expect(dm.bodyMetricEntries.isEmpty)
        #expect(dm.progressPhotoRecords.isEmpty)
        #expect(UserDefaults.standard.data(forKey: "activeWorkoutSession") == nil)
        #expect(UserDefaults.standard.stringArray(forKey: ExercisePickerPersistence.favoritesKey) == nil)
        #expect(UserDefaults.standard.object(forKey: FunnelAnalyticsStore.storageKey) == nil)
        #expect(UserDefaults.standard.data(forKey: UserDefaultsWeeklyRecapStore.storageKey) == nil)
        #expect(UserDefaults.standard.data(forKey: UserDefaultsCSVExerciseRemapStore.storageKey) == nil)
        #expect(UserDefaults.standard.data(forKey: UserDefaultsEaseBackInRampStore.storageKey) == nil)
        #expect(UserDefaults.standard.data(forKey: UserDefaultsRampInStore.storageKey) == nil)
        #expect(UserDefaults.standard.data(forKey: UserDefaultsExerciseSkipReasonStore.storageKey) == nil)
        #expect(!dm.globalExercises.isEmpty)
    }

    @Test @MainActor func eraseAllAppData_postsDidEraseUserDataNotification() throws {
        final class Flag: @unchecked Sendable {
            var posted = false
        }
        let container = try makeInMemoryContainer()
        let dm = DataManager(modelContainer: container)
        let flag = Flag()
        let token = NotificationCenter.default.addObserver(
            forName: .fitlogDidEraseUserData,
            object: nil,
            queue: .main
        ) { _ in
            flag.posted = true
        }
        defer { NotificationCenter.default.removeObserver(token) }

        dm.eraseAllAppData(createSafetyBackup: false)
        #expect(flag.posted)
    }

    @Test @MainActor func eraseAllAppData_withoutSafetyBackup_stillClearsUserData() throws {
        let container = try makeInMemoryContainer()
        let dm = DataManager(modelContainer: container)
        let conversationID = dm.coachChatStore.createConversation(title: "No backup erase")
        #expect(dm.coachChatStore.appendMessage(
            CoachChatMessage(role: .user, text: "Gone"),
            conversationID: conversationID
        ))

        dm.eraseAllAppData(createSafetyBackup: false)

        #expect(dm.coachChatStore.loadConversations().isEmpty)
        #expect(!dm.globalExercises.isEmpty)
    }

    @Test func bodyMetricsStore_eraseAll_deletesPhotoFilesOnDisk() throws {
        let dir = FileManager.default.temporaryDirectory.appending(
            path: "FitLogBodyErase_\(UUID().uuidString)",
            directoryHint: .isDirectory
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = BodyMetricsStore(baseDirectory: dir)
        let photoID = UUID()
        let fileName = try store.savePhotoFile(id: photoID, imageData: Data([0xFF, 0xD8, 0xFF]))
        store.savePhotoRecords([
            ProgressPhotoRecord(id: photoID, capturedAt: Date(), fileName: fileName)
        ])
        store.saveMetrics([
            BodyMetricEntry(id: UUID(), date: Date(), bodyWeightLb: 180)
        ])

        #expect(FileManager.default.fileExists(atPath: store.photoFileURL(fileName: fileName).path))

        store.eraseAll()

        #expect(store.loadMetrics().isEmpty)
        #expect(store.loadPhotoRecords().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: store.photoFileURL(fileName: fileName).path))
    }

    @MainActor
    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }
}

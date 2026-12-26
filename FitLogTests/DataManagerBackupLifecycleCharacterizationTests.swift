//
//  DataManagerBackupLifecycleCharacterizationTests.swift
//  FitLogTests
//
//  Pins rotating backups, snapshot restore helpers, merge-import, and erase
//  UserDefaults cleanup before those responsibilities move out of DataManager.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite(.serialized)
@MainActor
struct DataManagerBackupLifecycleCharacterizationTests {

    @Test func backupSnapshot_includesLiveLibraryHistoryProgramAndDisplayNames() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let workoutId = dm.createWorkout(name: "Snapshot Push")
        let custom = dm.addNewExercise(name: "Snapshot Lift", description: "", muscles: [.chest])
        dm.setLocalExerciseDisplayName(for: custom.id, customName: "Snapshot Alias")
        dm.setTrainingCycleWorkoutIds([workoutId])
        dm.appendCompletedSession(
            DataManagerTestSupport.completedSession(
                workout: Workout(id: workoutId, name: "Snapshot Push", exercises: []),
                startTime: Date(timeIntervalSince1970: 1_800_001_000)
            )
        )

        let snapshot = dm.backupSnapshot()
        #expect(snapshot.schemaVersion == currentSchemaVersion)
        #expect(snapshot.workouts.contains(where: { $0.id == workoutId }))
        #expect(snapshot.exercises.contains(where: { $0.id == custom.id }))
        #expect(snapshot.sessions.count == 1)
        #expect(snapshot.program.cycleEntries == [.workout(workoutId)])
        #expect(snapshot.displayNames[custom.id.uuidString] == "Snapshot Alias")
        #expect(snapshot.trainingLimitations != nil)
        #expect(snapshot.consistencyLock != nil)
    }

    @Test func rotateBackup_writesDecodableSnapshotAndCapsAtSeven() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        _ = dm.createWorkout(name: "Rotate Me")

        let directory = DataManagerTestSupport.rotatingBackupDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        guard FileManager.default.fileExists(atPath: directory.path) else { return }

        dm.rotateBackup()
        let decoded = DataManagerTestSupport.decodeRotatingBackups()
        #expect(decoded.contains(where: { snapshot in
            snapshot.workouts.contains(where: { $0.name == "Rotate Me" })
        }))
        #expect(DataManagerTestSupport.rotatingBackupFileNames().count <= 7)
    }

    @Test func pruneRotatingBackups_keepsNewestAndIgnoresNonBackupFiles() throws {
        let dir = FileManager.default.temporaryDirectory.appending(
            path: "FitLogCharPrune_\(UUID().uuidString)",
            directoryHint: .isDirectory
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let payload = Data("{}".utf8)
        try payload.write(to: dir.appending(path: "notes.json"), options: .atomic)
        for i in 0..<5 {
            let url = dir.appending(path: String(format: "backup_2026-12-26_%02d0000.json", i))
            try payload.write(to: url, options: .atomic)
            try FileManager.default.setAttributes(
                [.creationDate: Date(timeIntervalSince1970: TimeInterval(1_000 + i))],
                ofItemAtPath: url.path
            )
        }

        DataManager.pruneRotatingBackups(in: dir, keepingNewest: 2)

        let remaining = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .map(\.lastPathComponent)
            .sorted()
        #expect(remaining.contains("notes.json"))
        #expect(remaining.filter { $0.hasPrefix("backup_") }.count == 2)
        #expect(remaining.contains("backup_2026-12-26_040000.json"))
        #expect(remaining.contains("backup_2026-12-26_030000.json"))
    }

    @Test func purgeRotatingUserBackups_deletesBackupFilesOnly() throws {
        let directory = DataManagerTestSupport.rotatingBackupDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        guard FileManager.default.fileExists(atPath: directory.path) else { return }

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        dm.rotateBackup()
        #expect(!DataManagerTestSupport.rotatingBackupFileNames().isEmpty)

        dm.purgeRotatingUserBackups()
        #expect(DataManagerTestSupport.rotatingBackupFileNames().isEmpty)
    }

    @Test func restoreTrainingLimitations_nilLeavesStoreUnchanged() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let before = dm.limitationStore.loadEnvelope()

        var snapshot = dm.backupSnapshot()
        snapshot = BackupSnapshot(
            schemaVersion: snapshot.schemaVersion,
            exercises: snapshot.exercises,
            workouts: snapshot.workouts,
            sessions: snapshot.sessions,
            program: snapshot.program,
            displayNames: [:],
            trainingLimitations: nil
        )
        dm.restoreTrainingLimitations(from: snapshot)
        #expect(dm.limitationStore.loadEnvelope() == before)
    }

    @Test func restoreTrainingLimitations_presentEnvelope_savesAndPostsNotification() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let limitation = TrainingLimitation(
            id: UUID(),
            region: .shoulder,
            side: .left,
            movementPatterns: [],
            mode: .avoid,
            excludedExerciseIDs: [],
            excludedExerciseNames: [],
            allowedExerciseIDs: [],
            note: "char",
            status: .active,
            createdAt: Date(),
            updatedAt: Date(),
            reviewDate: nil,
            reviewSnoozedUntil: nil,
            resolvedAt: nil
        )
        let envelope = TrainingLimitationEnvelopeV1(
            limitations: [limitation],
            legacyNotesPromptDismissed: true
        )

        final class Flag: @unchecked Sendable { var posted = false }
        let flag = Flag()
        let token = NotificationCenter.default.addObserver(
            forName: .fitlogDidRestoreUserBackup,
            object: nil,
            queue: .main
        ) { _ in
            flag.posted = true
        }
        defer { NotificationCenter.default.removeObserver(token) }

        var snapshot = dm.backupSnapshot()
        snapshot = BackupSnapshot(
            schemaVersion: snapshot.schemaVersion,
            exercises: snapshot.exercises,
            workouts: snapshot.workouts,
            sessions: snapshot.sessions,
            program: snapshot.program,
            displayNames: [:],
            trainingLimitations: envelope
        )
        dm.restoreTrainingLimitations(from: snapshot)

        #expect(dm.limitationStore.loadEnvelope().limitations.map(\.id) == [limitation.id])
        #expect(flag.posted)
    }

    @Test func restoreConsistencyLock_nilLeavesStoreUnchanged() throws {
        let store = UserDefaultsConsistencyLockStore()
        let before = store.loadEnvelope()
        defer { try? store.saveEnvelope(before) }

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        var snapshot = dm.backupSnapshot()
        snapshot = BackupSnapshot(
            schemaVersion: snapshot.schemaVersion,
            exercises: snapshot.exercises,
            workouts: snapshot.workouts,
            sessions: snapshot.sessions,
            program: snapshot.program,
            displayNames: [:],
            consistencyLock: nil
        )
        dm.restoreConsistencyLock(from: snapshot)
        #expect(store.loadEnvelope() == before)
    }

    @Test func mergeImportedSessions_addsCustomExerciseAndIsIdempotent() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        dm.setTrainingCycleWorkoutIds([])
        let programBefore = dm.trainingProgram

        let customId = UUID()
        let snapshot = ExerciseSnapshot(exerciseId: customId, nameAtTimeOfLog: "Imported Curl")
        let row = WorkoutExercise(id: UUID(), resolution: .concrete(snapshot))
        let workout = Workout(id: UUID(), name: "Imported Arms", exercises: [row])
        let start = Date(timeIntervalSince1970: 1_800_002_000)
        let session = WorkoutSession(
            id: UUID(),
            workout: workout,
            startTime: start,
            endTime: start.addingTimeInterval(1800),
            exerciseLogs: [
                ExerciseLog(id: UUID(), workoutExercise: row, loggedSets: [])
            ]
        )

        dm.mergeImportedSessions([session])
        #expect(dm.completedSessions.contains(where: { $0.id == session.id }))
        #expect(dm.globalExercises.contains(where: { $0.id == customId && $0.isCustom }))
        #expect(dm.userWorkouts.contains(where: { $0.name == "Imported Arms" }))
        #expect(dm.trainingProgram.cycleEntries == programBefore.cycleEntries)
        #expect(dm.trainingProgram.sessionsPerWeek == programBefore.sessionsPerWeek)

        let sessionCount = dm.completedSessions.count
        let exerciseCount = dm.globalExercises.count
        let workoutCount = dm.userWorkouts.count
        dm.mergeImportedSessions([session])
        #expect(dm.completedSessions.count == sessionCount)
        #expect(dm.globalExercises.count == exerciseCount)
        #expect(dm.userWorkouts.count == workoutCount)
    }

    @Test func mergeImportedSessions_preservesActiveSession() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let liveWorkout = Workout(id: UUID(), name: "Live Push", exercises: [])
        let live = DataManagerTestSupport.inProgressSession(
            workout: liveWorkout,
            startTime: Date(timeIntervalSince1970: 1_800_002_100)
        )
        #expect(dm.sessionStore.upsertActiveSession(live))

        let imported = DataManagerTestSupport.completedSession(
            workout: Workout(id: UUID(), name: "Imported History", exercises: []),
            startTime: Date(timeIntervalSince1970: 1_800_002_200)
        )
        dm.mergeImportedSessions([imported])

        #expect(dm.sessionStore.loadActiveSession()?.id == live.id)
        #expect(dm.completedSessions.contains(where: { $0.id == imported.id }))
    }

    @Test func eraseAllAppData_clearsCSVRemapEaseBackInAndSkipReasonStores() throws {
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)

        UserDefaultsCSVExerciseRemapStore().save([
            CSVExerciseRemapRecord(
                importedNameKey: "char remap",
                importedDisplayName: "Char Remap",
                kind: .custom,
                libraryExerciseID: nil,
                libraryExerciseName: nil,
                customDisplayName: "Char Remap"
            )
        ])
        UserDefaults.standard.set(Data([0x01]), forKey: UserDefaultsEaseBackInRampStore.storageKey)
        UserDefaults.standard.set(Data([0x02]), forKey: UserDefaultsExerciseSkipReasonStore.storageKey)
        UserDefaults.standard.set(Data([0x03]), forKey: "activeWorkoutTimerTotalPaused")

        dm.eraseAllAppData(createSafetyBackup: false)

        #expect(UserDefaults.standard.data(forKey: UserDefaultsCSVExerciseRemapStore.storageKey) == nil)
        #expect(UserDefaults.standard.data(forKey: UserDefaultsEaseBackInRampStore.storageKey) == nil)
        #expect(UserDefaults.standard.data(forKey: UserDefaultsExerciseSkipReasonStore.storageKey) == nil)
        #expect(UserDefaults.standard.data(forKey: "activeWorkoutTimerTotalPaused") == nil)
        #expect(!dm.globalExercises.isEmpty)
        #expect(dm.userWorkouts.isEmpty)
    }

    @Test func overwriteWithImportedSnapshot_preservesInProgressWorkout() throws {
        let sourceContainer = try DataManagerTestSupport.inMemoryContainer()
        let source = DataManagerTestSupport.makeManager(container: sourceContainer)
        _ = source.createWorkout(name: "Imported Library")
        let snapshot = source.backupSnapshot()

        let destContainer = try DataManagerTestSupport.inMemoryContainer()
        let dest = DataManagerTestSupport.makeManager(container: destContainer)
        let liveId = dest.createWorkout(name: "Live Session Workout")
        let live = DataManagerTestSupport.inProgressSession(
            workout: dest.workout(id: liveId)!,
            startTime: Date()
        )
        #expect(dest.sessionStore.upsertActiveSession(live))

        dest.overwriteWithImportedSnapshot(snapshot)

        #expect(dest.userWorkouts.contains(where: { $0.name == "Imported Library" }))
        #expect(dest.userWorkouts.contains(where: { $0.id == liveId }))
        #expect(dest.sessionStore.loadActiveSession()?.id == live.id)
    }
}

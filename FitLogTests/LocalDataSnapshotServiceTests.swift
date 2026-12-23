//
//  LocalDataSnapshotServiceTests.swift
//  FitLogTests
//
//  Capture, pre-import undo, and safe restore against an isolated snapshot directory.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite(.serialized)
@MainActor
struct LocalDataSnapshotServiceTests {

    @Test func captureRecordsReasonCountsAndReloadsFromDisk() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        dm.dataTransferService.useLocalSnapshotDirectory(directory)
        _ = dm.createWorkout(name: "Snapshot Push")
        _ = dm.addNewExercise(name: "Snapshot Lift", description: "", muscles: [.chest])

        let createdAt = Date(timeIntervalSince1970: 1_810_000_000)
        let service = LocalDataSnapshotService(
            store: LocalDataSnapshotStore(directoryURL: directory),
            now: { createdAt }
        )
        service.bind(
            provider: { dm.backupSnapshot() },
            restorer: { dm.overwriteWithImportedSnapshot($0) }
        )

        let saved = try service.captureSnapshot(reason: .preImport(sourceName: "Fitbod"))
        #expect(saved.createdAt == createdAt)
        #expect(saved.reason == .preImport(sourceName: "Fitbod"))
        #expect(saved.workoutCount == dm.userWorkouts.count)
        #expect(saved.exerciseCount == dm.globalExercises.count)
        #expect(saved.byteSize > 0)

        let reloadedStore = LocalDataSnapshotStore(directoryURL: directory)
        let listed = reloadedStore.listSnapshots()
        #expect(listed.count == 1)
        #expect(listed[0].id == saved.id)
        #expect(listed[0].reason == .preImport(sourceName: "Fitbod"))
        #expect(service.undoablePreImportSnapshot()?.id == saved.id)
    }

    @Test func csvImportCapturesPreImportSnapshotAndUndoRestoresExactHistory() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        dm.dataTransferService.useLocalSnapshotDirectory(directory)

        let workoutId = dm.createWorkout(name: "Original Push")
        dm.appendCompletedSession(
            DataManagerTestSupport.completedSession(
                workout: Workout(id: workoutId, name: "Original Push", exercises: []),
                startTime: Date(timeIntervalSince1970: 1_800_000_600)
            )
        )
        let originalWorkoutIDs = dm.userWorkouts.map(\.id)
        let originalSessionIDs = dm.completedSessions.map(\.id)
        let originalExerciseIDs = Set(dm.globalExercises.map(\.id))

        let hevy = """
        title,start_time,end_time,exercise_title,set_index,set_type,weight_lbs,reps,rpe
        Hevy Push,"18 Dec 2026, 07:30","18 Dec 2026, 08:00",Imported Bench,0,normal,135,8,
        """
        let result = try dm.dataTransferService.importData(Data(hevy.utf8), format: .csv)
        guard case .thirdParty = result else {
            Issue.record("Expected a third-party merge")
            return
        }
        #expect(dm.completedSessions.count == originalSessionIDs.count + 1)
        #expect(dm.userWorkouts.contains { $0.name == "Hevy Push" })

        let snapshots = dm.dataTransferService.localSnapshots.listSnapshots()
        #expect(snapshots.contains { $0.reason == .preImport(sourceName: "Hevy") })
        let undoable = try #require(dm.dataTransferService.localSnapshots.undoablePreImportSnapshot())
        #expect(undoable.reason == .preImport(sourceName: "Hevy"))
        #expect(undoable.workoutCount == originalWorkoutIDs.count)

        try dm.dataTransferService.localSnapshots.undoLastImport()

        #expect(dm.userWorkouts.map(\.id) == originalWorkoutIDs)
        #expect(dm.completedSessions.map(\.id) == originalSessionIDs)
        #expect(Set(dm.globalExercises.map(\.id)).isSuperset(of: originalExerciseIDs))
        #expect(dm.completedSessions.contains { $0.workout.name == "Hevy Push" } == false)
        #expect(dm.userWorkouts.contains { $0.name == "Hevy Push" } == false)
        #expect(dm.dataTransferService.localSnapshots.undoablePreImportSnapshot() == nil)
        #expect(throws: LocalDataSnapshotError.noUndoableImport) {
            try dm.dataTransferService.localSnapshots.undoLastImport()
        }

        let afterUndo = dm.dataTransferService.localSnapshots.listSnapshots()
        #expect(afterUndo.contains { $0.reason == .preRestore })
        #expect(afterUndo.contains { $0.id == undoable.id })
    }

    @Test func restoreSnapshotWritesPreRestoreSafetyCopyThenOverwrites() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        dm.dataTransferService.useLocalSnapshotDirectory(directory)
        _ = dm.createWorkout(name: "Before Restore")

        let original = try dm.dataTransferService.localSnapshots.createManualSnapshot()
        _ = dm.createWorkout(name: "After Manual Snapshot")
        #expect(dm.userWorkouts.contains { $0.name == "After Manual Snapshot" })

        try dm.dataTransferService.localSnapshots.restoreSnapshot(id: original.id)

        #expect(dm.userWorkouts.contains { $0.name == "Before Restore" })
        #expect(dm.userWorkouts.contains { $0.name == "After Manual Snapshot" } == false)

        let snapshots = dm.dataTransferService.localSnapshots.listSnapshots()
        let safety = try #require(snapshots.first { $0.reason == .preRestore })
        let safetyPayload = try LocalDataSnapshotStore(directoryURL: directory).payload(for: safety.id)
        let safetySnapshot = try DataTransferService.importSnapshot(from: safetyPayload, format: .json)
        #expect(safetySnapshot.workouts.contains { $0.name == "After Manual Snapshot" })
        #expect(safetySnapshot.workouts.contains { $0.name == "Before Restore" })
    }

    @Test func jsonImportCapturesPreRestoreSnapshotOfLiveData() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let sourceContainer = try DataManagerTestSupport.inMemoryContainer()
        let source = DataManagerTestSupport.makeManager(container: sourceContainer)
        _ = source.createWorkout(name: "Imported Archive")
        let archive = try source.dataTransferService.makeArchiveData()

        let destinationContainer = try DataManagerTestSupport.inMemoryContainer()
        let destination = DataManagerTestSupport.makeManager(container: destinationContainer)
        destination.dataTransferService.useLocalSnapshotDirectory(directory)
        _ = destination.createWorkout(name: "Live Before Import")

        _ = try destination.dataTransferService.importData(archive, format: .json)
        #expect(destination.userWorkouts.contains { $0.name == "Imported Archive" })

        let snapshots = destination.dataTransferService.localSnapshots.listSnapshots()
        let preRestore = try #require(snapshots.first { $0.reason == .preRestore })
        let payload = try LocalDataSnapshotStore(directoryURL: directory).payload(for: preRestore.id)
        let captured = try DataTransferService.importSnapshot(from: payload, format: .json)
        #expect(captured.workouts.contains { $0.name == "Live Before Import" })
    }

    @Test func captureFailureDoesNotThrowFromBestEffortHook() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        let service = LocalDataSnapshotService(store: FailingSnapshotStore())
        service.bind(
            provider: { dm.backupSnapshot() },
            restorer: { dm.overwriteWithImportedSnapshot($0) }
        )
        #expect(service.captureBestEffort(reason: .manual) == nil)

        dm.dataTransferService.useLocalSnapshotDirectory(directory)
        _ = dm.createWorkout(name: "Still Imports")
        let hevy = """
        title,start_time,end_time,exercise_title,set_index,set_type,weight_lbs,reps,rpe
        Hevy Push,"18 Dec 2026, 07:30","18 Dec 2026, 08:00",Imported Bench,0,normal,135,8,
        """
        _ = try dm.dataTransferService.importData(Data(hevy.utf8), format: .csv)
        #expect(dm.completedSessions.contains { $0.workout.name == "Hevy Push" })
    }

    @Test func failedPreImportCaptureClearsEarlierUndoPointer() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        dm.dataTransferService.useLocalSnapshotDirectory(directory)
        _ = dm.createWorkout(name: "Original Push")

        let firstHevy = """
        title,start_time,end_time,exercise_title,set_index,set_type,weight_lbs,reps,rpe
        Hevy Push,"18 Dec 2026, 07:30","18 Dec 2026, 08:00",Imported Bench,0,normal,135,8,
        """
        _ = try dm.dataTransferService.importData(Data(firstHevy.utf8), format: .csv)
        #expect(dm.dataTransferService.localSnapshots.undoablePreImportSnapshot() != nil)

        let wrapping = ControllableSnapshotStore(inner: LocalDataSnapshotStore(directoryURL: directory))
        wrapping.failSaves = true
        dm.dataTransferService.localSnapshots.useStore(wrapping)
        let secondHevy = """
        title,start_time,end_time,exercise_title,set_index,set_type,weight_lbs,reps,rpe
        Hevy Pull,"19 Dec 2026, 07:30","19 Dec 2026, 08:00",Imported Row,0,normal,95,8,
        """
        _ = try dm.dataTransferService.importData(Data(secondHevy.utf8), format: .csv)
        #expect(dm.completedSessions.contains { $0.workout.name == "Hevy Pull" })
        #expect(dm.dataTransferService.localSnapshots.undoablePreImportSnapshot() == nil)
        #expect(LocalDataSnapshotStore(directoryURL: directory).loadManifest().lastUndoablePreImportSnapshotID == nil)
    }

    @Test func fullRestoreAndEraseClearUndoLastImport() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let sourceContainer = try DataManagerTestSupport.inMemoryContainer()
        let source = DataManagerTestSupport.makeManager(container: sourceContainer)
        _ = source.createWorkout(name: "Imported Archive")
        let archive = try source.dataTransferService.makeArchiveData()

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        dm.dataTransferService.useLocalSnapshotDirectory(directory)
        _ = dm.createWorkout(name: "Live Before Import")

        let hevy = """
        title,start_time,end_time,exercise_title,set_index,set_type,weight_lbs,reps,rpe
        Hevy Push,"18 Dec 2026, 07:30","18 Dec 2026, 08:00",Imported Bench,0,normal,135,8,
        """
        _ = try dm.dataTransferService.importData(Data(hevy.utf8), format: .csv)
        #expect(dm.dataTransferService.localSnapshots.undoablePreImportSnapshot() != nil)

        _ = try dm.dataTransferService.importData(archive, format: .json)
        #expect(dm.dataTransferService.localSnapshots.undoablePreImportSnapshot() == nil)

        _ = try dm.dataTransferService.importData(Data(hevy.utf8), format: .csv)
        #expect(dm.dataTransferService.localSnapshots.undoablePreImportSnapshot() != nil)
        dm.dataTransferService.captureDestructiveActionSnapshot(label: "Erase all app data")
        #expect(dm.dataTransferService.localSnapshots.undoablePreImportSnapshot() == nil)
    }

    @Test func restorePreservesInProgressWorkout() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        dm.dataTransferService.useLocalSnapshotDirectory(directory)
        let workoutId = dm.createWorkout(name: "Live Push")
        let snapshot = try dm.dataTransferService.localSnapshots.createManualSnapshot()
        let active = DataManagerTestSupport.inProgressSession(
            workout: Workout(id: workoutId, name: "Live Push", exercises: []),
            startTime: Date(timeIntervalSince1970: 1_800_100_000)
        )
        #expect(dm.sessionStore.upsertActiveSession(active))

        _ = dm.createWorkout(name: "After Snapshot")
        try dm.dataTransferService.localSnapshots.restoreSnapshot(id: snapshot.id)

        #expect(dm.sessionStore.loadActiveSession()?.id == active.id)
        #expect(dm.userWorkouts.contains { $0.name == "After Snapshot" } == false)
    }

    @Test func restoreKeepsLiveWorkoutRowsAndPersonalRecords() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        dm.dataTransferService.useLocalSnapshotDirectory(directory)

        let workoutId = dm.createWorkout(name: "Live Push")
        let bench = try #require(dm.globalExercises.first { $0.name == "Barbell Bench Press" })
        let workout = try #require(dm.workout(id: workoutId))
        let benchRow = try #require(dm.addExercise(
            to: workout,
            exercise: bench,
            recommendedSets: 3,
            recommendedReps: "8-12",
            configurationFields: [],
            recommendedConfigBySet: []
        ))
        let squat = try #require(dm.globalExercises.first { $0.name == "Back Squat (High Bar)" })
        dm.prStore.replaceAllFromBackup([
            DataManagerTestSupport.samplePersonalRecord(exerciseId: squat.id)
        ])
        let snapshot = try dm.dataTransferService.localSnapshots.createManualSnapshot()

        let liveWorkout = try #require(dm.workout(id: workoutId))
        let squatRow = try #require(dm.addExercise(
            to: liveWorkout,
            exercise: squat,
            recommendedSets: 3,
            recommendedReps: "5",
            configurationFields: [],
            recommendedConfigBySet: []
        ))
        var active = DataManagerTestSupport.inProgressSession(
            workout: try #require(dm.workout(id: workoutId)),
            startTime: Date(timeIntervalSince1970: 1_800_100_000)
        )
        active.exerciseLogs = [
            ExerciseLog(
                id: UUID(),
                workoutExercise: benchRow,
                loggedSets: [
                    LoggedSet(
                        id: UUID(),
                        weight: 315,
                        reps: 1,
                        restTime: 90,
                        timestamp: Date(timeIntervalSince1970: 1_800_100_100),
                        isWarmup: false,
                        configuration: [:],
                        dropSegments: []
                    )
                ]
            ),
            ExerciseLog(id: UUID(), workoutExercise: squatRow, loggedSets: [])
        ]
        #expect(dm.sessionStore.upsertActiveSession(active))
        dm.reconcilePersonalRecords(forExerciseId: bench.id, activeSession: active)
        #expect(!dm.prStore.currentBests(forExerciseId: bench.id).isEmpty)

        try dm.dataTransferService.localSnapshots.restoreSnapshot(id: snapshot.id)

        let restoredWorkout = try #require(dm.workout(id: workoutId))
        #expect(restoredWorkout.exercises.contains { $0.id == squatRow.id })
        #expect(restoredWorkout.exercises.filter { $0.exerciseId == squat.id }.count == 1)
        #expect(dm.sessionStore.loadActiveSession()?.exerciseLogs.contains { $0.workoutExercise.id == squatRow.id } == true)
        #expect(!dm.prStore.currentBests(forExerciseId: bench.id).isEmpty)
        #expect(!dm.prStore.currentBests(forExerciseId: squat.id).isEmpty)
    }

    @Test func restoreReattachesCustomFlexibleExerciseWithLiveMetadata() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        dm.dataTransferService.useLocalSnapshotDirectory(directory)
        let workoutId = dm.createWorkout(name: "Live Custom")
        let snapshot = try dm.dataTransferService.localSnapshots.createManualSnapshot()

        let custom = dm.addNewExercise(
            name: "Snapshot Cable Special",
            description: "Keep this metadata",
            muscles: [.chest]
        )
        dm.setLocalExerciseDisplayName(for: custom.id, customName: "Cable Alias")
        let liveWorkout = try #require(dm.workout(id: workoutId))
        let customRow = try #require(dm.addExercise(
            to: liveWorkout,
            exercise: custom,
            recommendedSets: 3,
            recommendedReps: "10",
            configurationFields: [],
            recommendedConfigBySet: []
        ))
        var active = DataManagerTestSupport.inProgressSession(
            workout: try #require(dm.workout(id: workoutId)),
            startTime: Date(timeIntervalSince1970: 1_800_200_000)
        )
        active.exerciseLogs = [
            ExerciseLog(id: UUID(), workoutExercise: customRow, loggedSets: [])
        ]
        #expect(dm.sessionStore.upsertActiveSession(active))

        try dm.dataTransferService.localSnapshots.restoreSnapshot(id: snapshot.id)

        let restored = try #require(dm.globalExercises.first { $0.id == custom.id })
        #expect(restored.name == "Snapshot Cable Special")
        #expect(restored.description == "Keep this metadata")
        #expect(restored.isCustom)
        #expect(dm.resolvedDisplayName(for: restored) == "Cable Alias")
        #expect(dm.workout(id: workoutId)?.exercises.contains { $0.id == customRow.id } == true)
    }

    @Test func restoreKeepsLiveWorkoutExercisesMissingFromTheSession() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        dm.dataTransferService.useLocalSnapshotDirectory(directory)
        let workoutId = dm.createWorkout(name: "Live Template")
        let snapshot = try dm.dataTransferService.localSnapshots.createManualSnapshot()

        let custom = dm.addNewExercise(
            name: "Unused Live Lift",
            description: "Still on the template",
            muscles: [.lats]
        )
        let liveWorkout = try #require(dm.workout(id: workoutId))
        let customRow = try #require(dm.addExercise(
            to: liveWorkout,
            exercise: custom,
            recommendedSets: 3,
            recommendedReps: "8",
            configurationFields: [],
            recommendedConfigBySet: []
        ))
        let staleSessionWorkout = Workout(id: workoutId, name: "Live Template", exercises: [])
        let active = DataManagerTestSupport.inProgressSession(
            workout: staleSessionWorkout,
            startTime: Date(timeIntervalSince1970: 1_800_300_000)
        )
        #expect(dm.sessionStore.upsertActiveSession(active))

        try dm.dataTransferService.localSnapshots.restoreSnapshot(id: snapshot.id)

        #expect(dm.globalExercises.contains { $0.id == custom.id })
        #expect(dm.workout(id: workoutId)?.exercises.contains { $0.id == customRow.id } == true)
    }

    @Test func deleteAccountPurgesLocalSnapshots() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        dm.dataTransferService.useLocalSnapshotDirectory(directory)
        _ = dm.createWorkout(name: "Secret History")
        _ = try dm.dataTransferService.localSnapshots.createManualSnapshot()
        #expect(!dm.dataTransferService.localSnapshots.listSnapshots().isEmpty)

        let auth = AuthViewModel()
        auth.setSignedInForTesting(userID: "apple-user-snapshots")
        await auth.deleteAccount(
            dataManager: dm,
            currentWorkout: CurrentWorkoutSessionViewModel(dataManager: dm),
            entitlementStore: EntitlementStore()
        )

        #expect(dm.dataTransferService.localSnapshots.listSnapshots().isEmpty)
        #expect(LocalDataSnapshotStore(directoryURL: directory).listSnapshots().isEmpty)
    }

    @Test func eraseAllKeepsSnapshotsWhileDeleteAccountStillPurges() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        dm.dataTransferService.useLocalSnapshotDirectory(directory)
        _ = dm.createWorkout(name: "Recoverable History")
        dm.dataTransferService.captureDestructiveActionSnapshot(label: "Erase all app data")
        dm.eraseAllAppData()

        #expect(!dm.dataTransferService.localSnapshots.listSnapshots().isEmpty)
        #expect(LocalDataSnapshotPresentation.eraseAllConfirmMessage.localizedCaseInsensitiveContains("local recovery snapshot"))

        let auth = AuthViewModel()
        auth.setSignedInForTesting(userID: "apple-user-erase-snapshots")
        await auth.deleteAccount(
            dataManager: dm,
            currentWorkout: CurrentWorkoutSessionViewModel(dataManager: dm),
            entitlementStore: EntitlementStore()
        )
        #expect(dm.dataTransferService.localSnapshots.listSnapshots().isEmpty)
        #expect(LocalDataSnapshotStore(directoryURL: directory).listSnapshots().isEmpty)
    }

    @Test func uiTestStoreResetPurgesCarbideSnapshots() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        dm.dataTransferService.useLocalSnapshotDirectory(directory)
        _ = dm.createWorkout(name: "UI Test Leftover")
        _ = try dm.dataTransferService.localSnapshots.createManualSnapshot()
        #expect(!dm.dataTransferService.localSnapshots.listSnapshots().isEmpty)

        dm.eraseAllAppData(createSafetyBackup: false)
        #expect(!dm.dataTransferService.localSnapshots.listSnapshots().isEmpty)

        FitLogUITestLaunch.purgeLocalSnapshotsForStoreReset(dm.dataTransferService)
        #expect(dm.dataTransferService.localSnapshots.listSnapshots().isEmpty)
        #expect(LocalDataSnapshotStore(directoryURL: directory).listSnapshots().isEmpty)
        #expect(snapshotJSONFiles(in: directory).isEmpty)
    }

    @Test func destructiveCaptureRecordsLabel() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let container = try DataManagerTestSupport.inMemoryContainer()
        let dm = DataManagerTestSupport.makeManager(container: container)
        dm.dataTransferService.useLocalSnapshotDirectory(directory)
        _ = dm.createWorkout(name: "Keep Until Erase")
        dm.dataTransferService.captureDestructiveActionSnapshot(label: "Erase all app data")

        let snapshot = try #require(dm.dataTransferService.localSnapshots.listSnapshots().first)
        #expect(snapshot.reason == .preDestructiveAction(label: "Erase all app data"))
        #expect(snapshot.workoutCount == dm.userWorkouts.count)
    }

    private func makeDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "CarbideSnapshotServiceTests_\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func snapshotJSONFiles(in directory: URL) -> [String] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return urls
            .map(\.lastPathComponent)
            .filter { $0.hasPrefix("snapshot_") && $0.hasSuffix(".json") }
            .sorted()
    }
}

private final class FailingSnapshotStore: LocalDataSnapshotStoring {
    var retentionLimit: Int { 10 }
    func loadManifest() -> LocalDataSnapshotManifest { LocalDataSnapshotManifest() }
    func listSnapshots() -> [LocalDataSnapshotMetadata] { [] }
    func saveSnapshot(payload: Data, metadata: LocalDataSnapshotMetadata) throws -> LocalDataSnapshotMetadata {
        throw LocalDataSnapshotError.writeFailed
    }
    func payload(for id: UUID) throws -> Data { throw LocalDataSnapshotError.snapshotNotFound }
    func deleteSnapshot(id: UUID) throws { throw LocalDataSnapshotError.snapshotNotFound }
    func setLastUndoablePreImportSnapshotID(_ id: UUID?) throws {}
    func deleteAll() {}
}

private final class ControllableSnapshotStore: LocalDataSnapshotStoring {
    let inner: LocalDataSnapshotStore
    var failSaves = false

    init(inner: LocalDataSnapshotStore) {
        self.inner = inner
    }

    var retentionLimit: Int { inner.retentionLimit }
    func loadManifest() -> LocalDataSnapshotManifest { inner.loadManifest() }
    func listSnapshots() -> [LocalDataSnapshotMetadata] { inner.listSnapshots() }
    func saveSnapshot(payload: Data, metadata: LocalDataSnapshotMetadata) throws -> LocalDataSnapshotMetadata {
        if failSaves { throw LocalDataSnapshotError.writeFailed }
        return try inner.saveSnapshot(payload: payload, metadata: metadata)
    }
    func payload(for id: UUID) throws -> Data { try inner.payload(for: id) }
    func deleteSnapshot(id: UUID) throws { try inner.deleteSnapshot(id: id) }
    func setLastUndoablePreImportSnapshotID(_ id: UUID?) throws {
        try inner.setLastUndoablePreImportSnapshotID(id)
    }
    func deleteAll() { inner.deleteAll() }
}

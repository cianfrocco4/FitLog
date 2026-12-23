//
//  LocalDataSnapshotStoreTests.swift
//  FitLogTests
//
//  Isolated-directory coverage for snapshot files, retention, and corrupt state.
//

import Foundation
import Testing
@testable import FitLog

struct LocalDataSnapshotStoreTests {

    @Test func saveAndReloadPersistsMetadataAndPayload() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let snapshot = makeBackup(workoutName: "Push Day", exerciseName: "Bench Press")
        let payload = try DataTransferService.makeExportData(format: .json, snapshot: snapshot)
        let createdAt = Date(timeIntervalSince1970: 1_800_000_000)
        let id = UUID()
        let metadata = LocalDataSnapshotMetadata(
            id: id,
            createdAt: createdAt,
            reason: .manual,
            workoutCount: snapshot.workouts.count,
            exerciseCount: snapshot.exercises.count,
            byteSize: 0,
            fileName: LocalDataSnapshotStore.fileName(for: id)
        )

        let store = LocalDataSnapshotStore(directoryURL: directory)
        let saved = try store.saveSnapshot(payload: payload, metadata: metadata)

        #expect(saved.id == id)
        #expect(saved.createdAt == createdAt)
        #expect(saved.reason == .manual)
        #expect(saved.workoutCount == 1)
        #expect(saved.exerciseCount == 1)
        #expect(saved.byteSize == payload.count)
        #expect(FileManager.default.fileExists(atPath: directory.appending(path: saved.fileName).path))
        #expect(try isExcludedFromBackup(directory))

        let reloaded = LocalDataSnapshotStore(directoryURL: directory)
        let listed = reloaded.listSnapshots()
        #expect(listed.count == 1)
        #expect(listed[0].id == id)
        #expect(listed[0].createdAt == createdAt)
        #expect(listed[0].workoutCount == 1)
        #expect(listed[0].exerciseCount == 1)
        #expect(listed[0].byteSize == payload.count)

        let loaded = try reloaded.payload(for: id)
        let restored = try DataTransferService.importSnapshot(from: loaded, format: .json)
        #expect(restored.workouts.map(\.name) == ["Push Day"])
        #expect(restored.exercises.map(\.name) == ["Bench Press"])
    }

    @Test func rollingRetentionPrunesOldestManifestEntriesAndFiles() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = LocalDataSnapshotStore(directoryURL: directory, retentionLimit: 10)
        var ids: [UUID] = []
        for index in 0..<12 {
            let snapshot = makeBackup(workoutName: "Workout \(index)", exerciseName: "Lift \(index)")
            let payload = try DataTransferService.makeExportData(format: .json, snapshot: snapshot)
            let id = UUID()
            ids.append(id)
            let metadata = LocalDataSnapshotMetadata(
                id: id,
                createdAt: Date(timeIntervalSince1970: TimeInterval(1_800_000_000 + index)),
                reason: .manual,
                workoutCount: snapshot.workouts.count,
                exerciseCount: snapshot.exercises.count,
                byteSize: payload.count,
                fileName: LocalDataSnapshotStore.fileName(for: id)
            )
            _ = try store.saveSnapshot(payload: payload, metadata: metadata)
        }

        let listed = store.listSnapshots()
        #expect(listed.count == 10)
        #expect(listed.map(\.id) == Array(ids.suffix(10).reversed()))

        let remainingFiles = snapshotJSONFiles(in: directory)
        #expect(remainingFiles.count == 10)
        #expect(!remainingFiles.contains(LocalDataSnapshotStore.fileName(for: ids[0])))
        #expect(!remainingFiles.contains(LocalDataSnapshotStore.fileName(for: ids[1])))
        #expect(remainingFiles.contains(LocalDataSnapshotStore.fileName(for: ids[11])))

        let reloaded = LocalDataSnapshotStore(directoryURL: directory, retentionLimit: 10)
        #expect(reloaded.listSnapshots().count == 10)
        #expect(snapshotJSONFiles(in: directory).count == 10)
    }

    @Test func corruptManifestRebuildsFromValidFilesAndDropsGarbage() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = LocalDataSnapshotStore(directoryURL: directory)
        let snapshot = makeBackup(workoutName: "Keep Me", exerciseName: "Row")
        let payload = try DataTransferService.makeExportData(format: .json, snapshot: snapshot)
        let id = UUID()
        _ = try store.saveSnapshot(
            payload: payload,
            metadata: LocalDataSnapshotMetadata(
                id: id,
                createdAt: Date(timeIntervalSince1970: 1_800_000_100),
                reason: .preRestore,
                workoutCount: 1,
                exerciseCount: 1,
                byteSize: payload.count,
                fileName: LocalDataSnapshotStore.fileName(for: id)
            )
        )

        try Data("not-json".utf8).write(
            to: directory.appending(path: LocalDataSnapshotStore.manifestFileName),
            options: .atomic
        )
        try Data("garbage".utf8).write(
            to: directory.appending(path: "snapshot_\(UUID().uuidString).json"),
            options: .atomic
        )

        let recovered = LocalDataSnapshotStore(directoryURL: directory)
        let listed = recovered.listSnapshots()
        #expect(listed.count == 1)
        #expect(listed[0].id == id)
        #expect(listed[0].workoutCount == 1)
        #expect(snapshotJSONFiles(in: directory).count == 1)
    }

    @Test func missingSnapshotFileIsDroppedFromManifest() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = LocalDataSnapshotStore(directoryURL: directory)
        let snapshot = makeBackup(workoutName: "Gone", exerciseName: "Curl")
        let payload = try DataTransferService.makeExportData(format: .json, snapshot: snapshot)
        let id = UUID()
        let saved = try store.saveSnapshot(
            payload: payload,
            metadata: LocalDataSnapshotMetadata(
                id: id,
                createdAt: Date(timeIntervalSince1970: 1_800_000_200),
                reason: .manual,
                workoutCount: 1,
                exerciseCount: 1,
                byteSize: payload.count,
                fileName: LocalDataSnapshotStore.fileName(for: id)
            )
        )

        try FileManager.default.removeItem(at: directory.appending(path: saved.fileName))
        #expect(store.listSnapshots().isEmpty)
        #expect(throws: LocalDataSnapshotError.snapshotNotFound) {
            _ = try store.payload(for: id)
        }
    }

    @Test func deleteRemovesManifestEntryAndFile() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = LocalDataSnapshotStore(directoryURL: directory)
        let snapshot = makeBackup(workoutName: "Delete Me", exerciseName: "Fly")
        let payload = try DataTransferService.makeExportData(format: .json, snapshot: snapshot)
        let id = UUID()
        let saved = try store.saveSnapshot(
            payload: payload,
            metadata: LocalDataSnapshotMetadata(
                id: id,
                createdAt: Date(),
                reason: .manual,
                workoutCount: 1,
                exerciseCount: 1,
                byteSize: payload.count,
                fileName: LocalDataSnapshotStore.fileName(for: id)
            )
        )
        try store.deleteSnapshot(id: id)
        #expect(store.listSnapshots().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: directory.appending(path: saved.fileName).path))
    }

    @Test func existingSnapshotDirectoryIsExcludedFromBackupOnEnsure() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = LocalDataSnapshotStore(directoryURL: directory)
        _ = store.listSnapshots()
        #expect(try isExcludedFromBackup(directory))

        let snapshot = makeBackup(workoutName: "Push Day", exerciseName: "Bench Press")
        let payload = try DataTransferService.makeExportData(format: .json, snapshot: snapshot)
        let id = UUID()
        _ = try store.saveSnapshot(
            payload: payload,
            metadata: LocalDataSnapshotMetadata(
                id: id,
                createdAt: Date(),
                reason: .manual,
                workoutCount: 1,
                exerciseCount: 1,
                byteSize: payload.count,
                fileName: LocalDataSnapshotStore.fileName(for: id)
            )
        )
        #expect(try isExcludedFromBackup(directory))
    }

    private func makeDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "CarbideSnapshotsTests_\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func isExcludedFromBackup(_ directory: URL) throws -> Bool {
        let values = try directory.resourceValues(forKeys: [.isExcludedFromBackupKey])
        return values.isExcludedFromBackup == true
    }

    private func snapshotJSONFiles(in directory: URL) -> [String] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return urls
            .map(\.lastPathComponent)
            .filter { $0.hasPrefix("snapshot_") && $0.hasSuffix(".json") }
            .sorted()
    }

    private func makeBackup(workoutName: String, exerciseName: String) -> BackupSnapshot {
        BackupSnapshot(
            schemaVersion: currentSchemaVersion,
            exercises: [
                Exercise(
                    id: UUID(),
                    name: exerciseName,
                    description: "",
                    targetedMuscles: [.chest],
                    isCustom: true
                )
            ],
            workouts: [Workout(id: UUID(), name: workoutName, exercises: [])],
            sessions: [],
            program: TrainingProgramState.empty(anchorDayKey: "2026-12-22"),
            displayNames: [:]
        )
    }
}

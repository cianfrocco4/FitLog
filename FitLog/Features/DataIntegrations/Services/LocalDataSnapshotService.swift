//
//  LocalDataSnapshotService.swift
//  FitLog
//
//  Capture, retention, restore, and 1-tap undo. Live data is read and written
//  through injected closures so this type stays independent of the live store façade.
//

import Foundation

@MainActor
final class LocalDataSnapshotService {
    typealias SnapshotProvider = () throws -> BackupSnapshot
    typealias SnapshotRestorer = (BackupSnapshot) throws -> Void

    private var store: any LocalDataSnapshotStoring
    private let now: () -> Date
    private var snapshotProvider: SnapshotProvider?
    private var snapshotRestorer: SnapshotRestorer?

    init(
        store: any LocalDataSnapshotStoring = LocalDataSnapshotStore(),
        now: @escaping () -> Date = Date.init
    ) {
        self.store = store
        self.now = now
    }

    func bind(provider: @escaping SnapshotProvider, restorer: @escaping SnapshotRestorer) {
        snapshotProvider = provider
        snapshotRestorer = restorer
    }

    func listSnapshots() -> [LocalDataSnapshotMetadata] {
        store.listSnapshots()
    }

    func latestSnapshot() -> LocalDataSnapshotMetadata? {
        listSnapshots().first
    }

    func undoablePreImportSnapshot() -> LocalDataSnapshotMetadata? {
        let manifest = store.loadManifest()
        guard let id = manifest.lastUndoablePreImportSnapshotID else { return nil }
        return manifest.snapshots.first(where: { $0.id == id })
    }

    /// Best-effort capture used by automatic hooks. Failures never throw.
    /// A new third-party import always clears the previous undo pointer first so a
    /// failed capture cannot reuse an older `.preImport` snapshot.
    @discardableResult
    func captureBestEffort(reason: LocalDataSnapshotReason) -> LocalDataSnapshotMetadata? {
        if case .preImport = reason {
            clearUndoLastImport()
        }
        return try? captureSnapshot(reason: reason)
    }

    func clearUndoLastImport() {
        try? store.setLastUndoablePreImportSnapshotID(nil)
    }

    func deleteAllSnapshots() {
        store.deleteAll()
    }

    @discardableResult
    func captureSnapshot(reason: LocalDataSnapshotReason) throws -> LocalDataSnapshotMetadata {
        guard let snapshotProvider else { throw LocalDataSnapshotError.unbound }
        let snapshot = try snapshotProvider()
        let payload = try DataTransferService.makeExportData(format: .json, snapshot: snapshot)
        let id = UUID()
        let metadata = LocalDataSnapshotMetadata(
            id: id,
            createdAt: now(),
            reason: reason,
            workoutCount: snapshot.workouts.count,
            exerciseCount: snapshot.exercises.count,
            byteSize: payload.count,
            fileName: LocalDataSnapshotStore.fileName(for: id)
        )
        return try store.saveSnapshot(payload: payload, metadata: metadata)
    }

    func createManualSnapshot() throws -> LocalDataSnapshotMetadata {
        try captureSnapshot(reason: .manual)
    }

    /// Restores `id` after writing a `.preRestore` safety snapshot of live data.
    /// The target payload is loaded first so retention pruning cannot drop it.
    func restoreSnapshot(id: UUID) throws {
        guard let snapshotRestorer else { throw LocalDataSnapshotError.unbound }
        let snapshot = try decodedSnapshot(id: id)
        do {
            _ = try captureSnapshot(reason: .preRestore)
        } catch {
            throw LocalDataSnapshotError.safetySnapshotFailed
        }
        try snapshotRestorer(snapshot)
        clearUndoLastImport()
    }

    /// Restores the most recent unused `.preImport` snapshot and clears 1-tap undo.
    func undoLastImport() throws {
        guard let metadata = undoablePreImportSnapshot() else {
            throw LocalDataSnapshotError.noUndoableImport
        }
        try restoreSnapshot(id: metadata.id)
        try? store.setLastUndoablePreImportSnapshotID(nil)
    }

    func deleteSnapshot(id: UUID) throws {
        try store.deleteSnapshot(id: id)
    }

    func useStore(_ store: any LocalDataSnapshotStoring) {
        self.store = store
    }

    private func decodedSnapshot(id: UUID) throws -> BackupSnapshot {
        let data: Data
        do {
            data = try store.payload(for: id)
        } catch let error as LocalDataSnapshotError {
            throw error
        } catch {
            throw LocalDataSnapshotError.unreadableSnapshot
        }
        do {
            return try DataTransferService.importSnapshot(from: data, format: .json)
        } catch {
            throw LocalDataSnapshotError.unreadableSnapshot
        }
    }
}

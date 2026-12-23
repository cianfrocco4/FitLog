//
//  LocalDataSnapshotStore.swift
//  FitLog
//
//  File-backed rolling JSON snapshot store. Directory is injectable for tests.
//  Writes are atomic; retention pruning updates the manifest and disk together.
//

import Foundation

protocol LocalDataSnapshotStoring: AnyObject {
    var retentionLimit: Int { get }
    func loadManifest() -> LocalDataSnapshotManifest
    func listSnapshots() -> [LocalDataSnapshotMetadata]
    func saveSnapshot(payload: Data, metadata: LocalDataSnapshotMetadata) throws -> LocalDataSnapshotMetadata
    func payload(for id: UUID) throws -> Data
    func deleteSnapshot(id: UUID) throws
    func setLastUndoablePreImportSnapshotID(_ id: UUID?) throws
    func deleteAll()
}

final class LocalDataSnapshotStore: LocalDataSnapshotStoring {
    static let defaultRetentionLimit = 10
    static let directoryName = "CarbideSnapshots"
    static let manifestFileName = "manifest.json"

    let directoryURL: URL
    let retentionLimit: Int
    private let fileManager: FileManager

    init(
        directoryURL: URL = LocalDataSnapshotStore.defaultDirectoryURL(),
        retentionLimit: Int = LocalDataSnapshotStore.defaultRetentionLimit,
        fileManager: FileManager = .default
    ) {
        self.directoryURL = directoryURL
        self.retentionLimit = max(1, retentionLimit)
        self.fileManager = fileManager
    }

    static func defaultDirectoryURL() -> URL {
        URL.applicationSupportDirectory.appending(path: directoryName, directoryHint: .isDirectory)
    }

    func loadManifest() -> LocalDataSnapshotManifest {
        reconcileAndLoad()
    }

    func listSnapshots() -> [LocalDataSnapshotMetadata] {
        reconcileAndLoad().snapshots.sorted { $0.createdAt > $1.createdAt }
    }

    func saveSnapshot(payload: Data, metadata: LocalDataSnapshotMetadata) throws -> LocalDataSnapshotMetadata {
        try ensureDirectory()
        var stored = metadata
        stored.byteSize = payload.count
        if stored.fileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            stored.fileName = Self.fileName(for: stored.id)
        }

        var manifest = reconcileAndLoad()
        let fileURL = directoryURL.appending(path: stored.fileName)
        do {
            try payload.write(to: fileURL, options: .atomic)
        } catch {
            throw LocalDataSnapshotError.writeFailed
        }

        manifest.snapshots.removeAll { $0.id == stored.id }
        manifest.snapshots.append(stored)
        if case .preImport = stored.reason {
            manifest.lastUndoablePreImportSnapshotID = stored.id
        }

        let pruned = prune(&manifest)
        do {
            try writeManifest(manifest)
        } catch {
            try? fileManager.removeItem(at: fileURL)
            throw LocalDataSnapshotError.writeFailed
        }
        deleteFiles(named: pruned)
        return stored
    }

    func payload(for id: UUID) throws -> Data {
        let manifest = reconcileAndLoad()
        guard let metadata = manifest.snapshots.first(where: { $0.id == id }) else {
            throw LocalDataSnapshotError.snapshotNotFound
        }
        let url = directoryURL.appending(path: metadata.fileName)
        guard fileManager.fileExists(atPath: url.path) else {
            throw LocalDataSnapshotError.snapshotNotFound
        }
        do {
            return try Data(contentsOf: url)
        } catch {
            throw LocalDataSnapshotError.unreadableSnapshot
        }
    }

    func deleteSnapshot(id: UUID) throws {
        var manifest = reconcileAndLoad()
        guard let metadata = manifest.snapshots.first(where: { $0.id == id }) else {
            throw LocalDataSnapshotError.snapshotNotFound
        }
        manifest.snapshots.removeAll { $0.id == id }
        if manifest.lastUndoablePreImportSnapshotID == id {
            manifest.lastUndoablePreImportSnapshotID = nil
        }
        try writeManifest(manifest)
        let url = directoryURL.appending(path: metadata.fileName)
        try? fileManager.removeItem(at: url)
    }

    func setLastUndoablePreImportSnapshotID(_ id: UUID?) throws {
        var manifest = reconcileAndLoad()
        if let id, !manifest.snapshots.contains(where: { $0.id == id }) {
            manifest.lastUndoablePreImportSnapshotID = nil
        } else {
            manifest.lastUndoablePreImportSnapshotID = id
        }
        try writeManifest(manifest)
    }

    func deleteAll() {
        try? fileManager.removeItem(at: directoryURL)
        try? ensureDirectory()
        try? writeManifest(LocalDataSnapshotManifest())
    }

    static func fileName(for id: UUID) -> String {
        "snapshot_\(id.uuidString).json"
    }

    // MARK: - Internals

    private func ensureDirectory() throws {
        if !fileManager.fileExists(atPath: directoryURL.path) {
            try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        }
        try excludeDirectoryFromBackup()
    }

    /// Snapshots stay on-device; keep `CarbideSnapshots/` out of iCloud and iTunes backups.
    private func excludeDirectoryFromBackup() throws {
        var url = directoryURL
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }

    private func manifestURL() -> URL {
        directoryURL.appending(path: Self.manifestFileName)
    }

    @discardableResult
    private func reconcileAndLoad() -> LocalDataSnapshotManifest {
        try? ensureDirectory()
        var manifest = readManifestFromDisk() ?? rebuildManifestFromDisk()
        let repaired = repair(&manifest)
        if repaired {
            try? writeManifest(manifest)
        }
        return manifest
    }

    private func readManifestFromDisk() -> LocalDataSnapshotManifest? {
        let url = manifestURL()
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = Self.manifestDateDecoding
        return try? decoder.decode(LocalDataSnapshotManifest.self, from: data)
    }

    private func rebuildManifestFromDisk() -> LocalDataSnapshotManifest {
        var snapshots: [LocalDataSnapshotMetadata] = []
        for url in snapshotFileURLs() {
            if let metadata = metadataFromOrphanFile(url) {
                snapshots.append(metadata)
            } else {
                try? fileManager.removeItem(at: url)
            }
        }
        snapshots.sort { $0.createdAt > $1.createdAt }
        return LocalDataSnapshotManifest(snapshots: snapshots)
    }

    /// Drops missing files, corrupt payloads, duplicate ids, and files not listed in the manifest.
    private func repair(_ manifest: inout LocalDataSnapshotManifest) -> Bool {
        var changed = false
        var kept: [LocalDataSnapshotMetadata] = []
        var seen = Set<UUID>()
        var referencedFiles = Set<String>()

        for entry in manifest.snapshots {
            if seen.contains(entry.id) {
                changed = true
                continue
            }
            let url = directoryURL.appending(path: entry.fileName)
            guard fileManager.fileExists(atPath: url.path),
                  let data = try? Data(contentsOf: url),
                  (try? DataTransferService.importSnapshot(from: data, format: .json)) != nil
            else {
                try? fileManager.removeItem(at: url)
                changed = true
                continue
            }
            seen.insert(entry.id)
            referencedFiles.insert(entry.fileName)
            var updated = entry
            if updated.byteSize != data.count {
                updated.byteSize = data.count
                changed = true
            }
            kept.append(updated)
        }

        for url in snapshotFileURLs() where !referencedFiles.contains(url.lastPathComponent) {
            try? fileManager.removeItem(at: url)
            changed = true
        }

        if let undoID = manifest.lastUndoablePreImportSnapshotID,
           !kept.contains(where: { $0.id == undoID }) {
            manifest.lastUndoablePreImportSnapshotID = nil
            changed = true
        }

        if kept.count != manifest.snapshots.count {
            changed = true
        }
        manifest.snapshots = kept
        manifest.schemaVersion = LocalDataSnapshotManifest.currentSchemaVersion
        return changed
    }

    private func prune(_ manifest: inout LocalDataSnapshotManifest) -> [String] {
        let ordered = manifest.snapshots.sorted { $0.createdAt > $1.createdAt }
        guard ordered.count > retentionLimit else {
            manifest.snapshots = ordered
            return []
        }
        let kept = Array(ordered.prefix(retentionLimit))
        let dropped = Array(ordered.dropFirst(retentionLimit))
        manifest.snapshots = kept
        if let undoID = manifest.lastUndoablePreImportSnapshotID,
           !kept.contains(where: { $0.id == undoID }) {
            manifest.lastUndoablePreImportSnapshotID = nil
        }
        return dropped.map(\.fileName)
    }

    private func writeManifest(_ manifest: LocalDataSnapshotManifest) throws {
        try ensureDirectory()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = Self.manifestDateEncoding
        let data = try encoder.encode(manifest)
        try data.write(to: manifestURL(), options: .atomic)
    }

    private func deleteFiles(named names: [String]) {
        for name in names {
            try? fileManager.removeItem(at: directoryURL.appending(path: name))
        }
    }

    private func snapshotFileURLs() -> [URL] {
        let urls = (try? fileManager.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        return urls.filter {
            $0.lastPathComponent.hasPrefix("snapshot_") && $0.pathExtension.lowercased() == "json"
        }
    }

    private func metadataFromOrphanFile(_ url: URL) -> LocalDataSnapshotMetadata? {
        guard let data = try? Data(contentsOf: url),
              let snapshot = try? DataTransferService.importSnapshot(from: data, format: .json)
        else {
            return nil
        }
        let id = uuidFromSnapshotFileName(url.lastPathComponent) ?? UUID()
        let createdAt = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
            ?? Date()
        return LocalDataSnapshotMetadata(
            id: id,
            createdAt: createdAt,
            reason: .manual,
            workoutCount: snapshot.workouts.count,
            exerciseCount: snapshot.exercises.count,
            byteSize: data.count,
            fileName: url.lastPathComponent
        )
    }

    private static var manifestDateEncoding: JSONEncoder.DateEncodingStrategy {
        .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.timeIntervalSince1970)
        }
    }

    private static var manifestDateDecoding: JSONDecoder.DateDecodingStrategy {
        .custom { decoder in
            let container = try decoder.singleValueContainer()
            let interval = try container.decode(Double.self)
            return Date(timeIntervalSince1970: interval)
        }
    }

    private func uuidFromSnapshotFileName(_ name: String) -> UUID? {
        let prefix = "snapshot_"
        guard name.hasPrefix(prefix), name.hasSuffix(".json") else { return nil }
        let start = name.index(name.startIndex, offsetBy: prefix.count)
        let end = name.index(name.endIndex, offsetBy: -5)
        guard start < end else { return nil }
        return UUID(uuidString: String(name[start..<end]))
    }
}

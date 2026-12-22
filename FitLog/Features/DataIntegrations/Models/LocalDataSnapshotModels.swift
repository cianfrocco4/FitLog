//
//  LocalDataSnapshotModels.swift
//  FitLog
//
//  Metadata and errors for on-device JSON snapshots. Persistence stays in
//  LocalDataSnapshotStore; restore reuses DataTransferPayload encoding.
//

import Foundation

enum LocalDataSnapshotReason: Codable, Equatable, Hashable, Sendable {
    case preImport(sourceName: String)
    case preRestore
    case preDestructiveAction(label: String)
    case manual

    private enum CodingKeys: String, CodingKey {
        case type
        case sourceName
        case label
    }

    private enum ReasonType: String, Codable {
        case preImport
        case preRestore
        case preDestructiveAction
        case manual
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(ReasonType.self, forKey: .type)
        switch type {
        case .preImport:
            let sourceName = try container.decodeIfPresent(String.self, forKey: .sourceName) ?? ""
            self = .preImport(sourceName: sourceName)
        case .preRestore:
            self = .preRestore
        case .preDestructiveAction:
            let label = try container.decodeIfPresent(String.self, forKey: .label) ?? ""
            self = .preDestructiveAction(label: label)
        case .manual:
            self = .manual
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .preImport(let sourceName):
            try container.encode(ReasonType.preImport, forKey: .type)
            try container.encode(sourceName, forKey: .sourceName)
        case .preRestore:
            try container.encode(ReasonType.preRestore, forKey: .type)
        case .preDestructiveAction(let label):
            try container.encode(ReasonType.preDestructiveAction, forKey: .type)
            try container.encode(label, forKey: .label)
        case .manual:
            try container.encode(ReasonType.manual, forKey: .type)
        }
    }
}

struct LocalDataSnapshotMetadata: Codable, Equatable, Identifiable, Hashable, Sendable {
    var id: UUID
    var createdAt: Date
    var reason: LocalDataSnapshotReason
    var workoutCount: Int
    var exerciseCount: Int
    var byteSize: Int
    var fileName: String
}

struct LocalDataSnapshotManifest: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1

    var schemaVersion: Int
    var snapshots: [LocalDataSnapshotMetadata]
    /// Most recent pre-import snapshot that 1-tap Undo may restore. Cleared after undo.
    var lastUndoablePreImportSnapshotID: UUID?

    init(
        schemaVersion: Int = LocalDataSnapshotManifest.currentSchemaVersion,
        snapshots: [LocalDataSnapshotMetadata] = [],
        lastUndoablePreImportSnapshotID: UUID? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.snapshots = snapshots
        self.lastUndoablePreImportSnapshotID = lastUndoablePreImportSnapshotID
    }
}

enum LocalDataSnapshotError: LocalizedError, Equatable {
    case unbound
    case snapshotNotFound
    case unreadableSnapshot
    case writeFailed
    case safetySnapshotFailed
    case noUndoableImport

    var errorDescription: String? {
        switch self {
        case .unbound:
            return "Local snapshots are not ready yet."
        case .snapshotNotFound:
            return "That snapshot is no longer on this device."
        case .unreadableSnapshot:
            return "That snapshot could not be read."
        case .writeFailed:
            return "Could not save a local snapshot."
        case .safetySnapshotFailed:
            return "Could not save a safety snapshot, so restore was cancelled."
        case .noUndoableImport:
            return "There is no recent import to undo."
        }
    }
}

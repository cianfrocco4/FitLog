//
//  ConsistencyLockModels.swift
//  FitLog
//
//  Pause-window records for streak-preserving Consistency Lock.
//  Persisted in a versioned UserDefaults JSON envelope so Schema V6 stays untouched.
//

import Foundation

enum ConsistencyLockReason: String, Codable, CaseIterable, Sendable, Identifiable {
    case plannedBreak
    case travel
    case injuryRecovery
    case other

    var id: String { rawValue }

    var displayTitle: String {
        switch self {
        case .plannedBreak: return "Planned break"
        case .travel: return "Travel"
        case .injuryRecovery: return "Injury recovery"
        case .other: return "Other"
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? ""
        self = ConsistencyLockReason(rawValue: raw) ?? .other
    }
}

struct ConsistencyLockWindow: Codable, Equatable, Sendable, Identifiable {
    var id: UUID
    var startDate: Date
    var plannedEndDate: Date?
    var endedAt: Date?
    var reason: ConsistencyLockReason
    var note: String?

    init(
        id: UUID = UUID(),
        startDate: Date,
        plannedEndDate: Date? = nil,
        endedAt: Date? = nil,
        reason: ConsistencyLockReason,
        note: String? = nil
    ) {
        self.id = id
        self.startDate = startDate
        self.plannedEndDate = plannedEndDate
        self.endedAt = endedAt
        self.reason = reason
        self.note = ConsistencyLockNoteSanitizer.clean(note)
    }

    var isActive: Bool { endedAt == nil }

    func sanitized() -> ConsistencyLockWindow {
        ConsistencyLockWindow(
            id: id,
            startDate: startDate,
            plannedEndDate: plannedEndDate,
            endedAt: endedAt,
            reason: reason,
            note: note
        )
    }
}

struct ConsistencyLockEnvelopeV1: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1

    var schemaVersion: Int
    var windows: [ConsistencyLockWindow]

    static let empty = ConsistencyLockEnvelopeV1(
        schemaVersion: currentSchemaVersion,
        windows: []
    )

    init(
        schemaVersion: Int = currentSchemaVersion,
        windows: [ConsistencyLockWindow] = []
    ) {
        self.schemaVersion = schemaVersion
        self.windows = windows
    }
}

enum ConsistencyLockNoteSanitizer {
    static let maxGraphemes = LimitationNoteSanitizer.maxGraphemes

    static func clean(_ raw: String?) -> String? {
        LimitationNoteSanitizer.clean(raw)
    }
}

enum ConsistencyLockStoreError: Error, Equatable {
    case encodingFailed
    case notFound
    case alreadyActive
    case invalidRange
    case noActiveLock
}

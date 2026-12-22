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
    /// Instant the lock was activated. Used so a workout finished earlier the same day does not auto-resume.
    var startedAt: Date
    var plannedEndDate: Date?
    var endedAt: Date?
    var reason: ConsistencyLockReason
    var note: String?
    /// Civil `yyyy-MM-dd` keys so pause boundaries survive time-zone changes.
    var startDayKey: String
    var plannedEndDayKey: String?
    var endedDayKey: String?
    var timeZoneIdentifier: String

    init(
        id: UUID = UUID(),
        startDate: Date,
        startedAt: Date? = nil,
        plannedEndDate: Date? = nil,
        endedAt: Date? = nil,
        reason: ConsistencyLockReason,
        note: String? = nil,
        startDayKey: String? = nil,
        plannedEndDayKey: String? = nil,
        endedDayKey: String? = nil,
        timeZoneIdentifier: String = TimeZone.current.identifier,
        calendar: Calendar = .current
    ) {
        self.id = id
        self.startDate = startDate
        self.startedAt = startedAt ?? startDate
        self.plannedEndDate = plannedEndDate
        self.endedAt = endedAt
        self.reason = reason
        self.note = ConsistencyLockNoteSanitizer.clean(note)
        self.startDayKey = startDayKey ?? ConsistencyLockCalendar.dayKey(for: startDate, calendar: calendar)
        self.plannedEndDayKey = plannedEndDayKey ?? plannedEndDate.map { ConsistencyLockCalendar.dayKey(for: $0, calendar: calendar) }
        self.endedDayKey = endedDayKey ?? endedAt.map { ConsistencyLockCalendar.dayKey(for: $0, calendar: calendar) }
        self.timeZoneIdentifier = timeZoneIdentifier
    }

    var isActive: Bool { endedAt == nil }

    func sanitized(calendar: Calendar = .current) -> ConsistencyLockWindow {
        ConsistencyLockWindow(
            id: id,
            startDate: startDate,
            startedAt: startedAt,
            plannedEndDate: plannedEndDate,
            endedAt: endedAt,
            reason: reason,
            note: note,
            startDayKey: startDayKey,
            plannedEndDayKey: plannedEndDayKey,
            endedDayKey: endedDayKey,
            timeZoneIdentifier: timeZoneIdentifier,
            calendar: calendar
        )
    }

    func rehydrated(using calendar: Calendar) -> ConsistencyLockWindow {
        var next = sanitized(calendar: calendar)
        if let start = ConsistencyLockCalendar.date(fromDayKey: startDayKey, calendar: calendar) {
            next.startDate = start
        }
        if let plannedEndDayKey,
           let planned = ConsistencyLockCalendar.date(fromDayKey: plannedEndDayKey, calendar: calendar) {
            next.plannedEndDate = planned
        }
        if let endedDayKey,
           let ended = ConsistencyLockCalendar.date(fromDayKey: endedDayKey, calendar: calendar) {
            // Keep the original resume instant when it still falls on the stored civil day.
            if let endedAt, ConsistencyLockCalendar.dayKey(for: endedAt, calendar: calendar) == endedDayKey {
                next.endedAt = endedAt
            } else {
                next.endedAt = ended
            }
        }
        return next
    }

    func stamped(using calendar: Calendar) -> ConsistencyLockWindow {
        var next = sanitized(calendar: calendar)
        next.startDayKey = ConsistencyLockCalendar.dayKey(for: startDate, calendar: calendar)
        next.plannedEndDayKey = plannedEndDate.map { ConsistencyLockCalendar.dayKey(for: $0, calendar: calendar) }
        next.endedDayKey = endedAt.map { ConsistencyLockCalendar.dayKey(for: $0, calendar: calendar) }
        next.timeZoneIdentifier = calendar.timeZone.identifier
        return next
    }

    /// Keep stored civil day keys when present so backup restore cannot rewrite them from absolute dates.
    func preservingDayKeys(using calendar: Calendar) -> ConsistencyLockWindow {
        if ConsistencyLockCalendar.date(fromDayKey: startDayKey, calendar: calendar) != nil {
            return rehydrated(using: calendar)
        }
        return stamped(using: calendar)
    }

    private enum CodingKeys: String, CodingKey {
        case id, startDate, startedAt, plannedEndDate, endedAt, reason, note
        case startDayKey, plannedEndDayKey, endedDayKey, timeZoneIdentifier
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        startDate = try container.decode(Date.self, forKey: .startDate)
        startedAt = try container.decodeIfPresent(Date.self, forKey: .startedAt) ?? startDate
        plannedEndDate = try container.decodeIfPresent(Date.self, forKey: .plannedEndDate)
        endedAt = try container.decodeIfPresent(Date.self, forKey: .endedAt)
        reason = try container.decode(ConsistencyLockReason.self, forKey: .reason)
        note = ConsistencyLockNoteSanitizer.clean(try container.decodeIfPresent(String.self, forKey: .note))
        startDayKey = try container.decodeIfPresent(String.self, forKey: .startDayKey)
            ?? ConsistencyLockCalendar.dayKey(for: startDate, calendar: .current)
        plannedEndDayKey = try container.decodeIfPresent(String.self, forKey: .plannedEndDayKey)
            ?? plannedEndDate.map { ConsistencyLockCalendar.dayKey(for: $0, calendar: .current) }
        endedDayKey = try container.decodeIfPresent(String.self, forKey: .endedDayKey)
            ?? endedAt.map { ConsistencyLockCalendar.dayKey(for: $0, calendar: .current) }
        timeZoneIdentifier = try container.decodeIfPresent(String.self, forKey: .timeZoneIdentifier)
            ?? TimeZone.current.identifier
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

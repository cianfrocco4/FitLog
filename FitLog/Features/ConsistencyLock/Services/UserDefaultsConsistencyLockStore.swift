//
//  UserDefaultsConsistencyLockStore.swift
//  FitLog
//
//  Local-first Codable JSON store. Corrupt payloads return an empty envelope.
//

import Foundation
import os

private let consistencyLockStoreLog = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.fitlog",
    category: "ConsistencyLock"
)

final class UserDefaultsConsistencyLockStore: ConsistencyLockStore, @unchecked Sendable {
    static let storageKey = "fitlog.consistencyLock.v1"

    private let defaults: UserDefaults
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let calendarOverride: Calendar?

    init(defaults: UserDefaults = .standard, calendar: Calendar? = nil) {
        self.defaults = defaults
        self.encoder = JSONEncoder()
        self.decoder = JSONDecoder()
        self.calendarOverride = calendar
    }

    private var calendar: Calendar {
        calendarOverride ?? Calendar.autoupdatingCurrent
    }

    func loadEnvelope() -> ConsistencyLockEnvelopeV1 {
        guard let data = defaults.data(forKey: Self.storageKey) else {
            return .empty
        }
        do {
            var envelope = try decoder.decode(ConsistencyLockEnvelopeV1.self, from: data)
            envelope.windows = envelope.windows.map { $0.preservingDayKeys(using: calendar) }
            return envelope
        } catch {
            consistencyLockStoreLog.error("Consistency Lock payload unreadable; returning empty envelope")
            return .empty
        }
    }

    func saveEnvelope(_ envelope: ConsistencyLockEnvelopeV1) throws {
        var payload = envelope
        payload.schemaVersion = ConsistencyLockEnvelopeV1.currentSchemaVersion
        payload.windows = payload.windows.map { $0.preservingDayKeys(using: calendar) }
        do {
            let data = try encoder.encode(payload)
            defaults.set(data, forKey: Self.storageKey)
        } catch {
            consistencyLockStoreLog.error("Consistency Lock payload could not be encoded")
            throw ConsistencyLockStoreError.encodingFailed
        }
    }

    func loadAll() -> [ConsistencyLockWindow] {
        loadEnvelope().windows.sorted { $0.startDate > $1.startDate }
    }

    func reload() -> [ConsistencyLockWindow] {
        loadAll()
    }

    func activeLock(asOf now: Date, calendar: Calendar) -> ConsistencyLockWindow? {
        try? expireElapsed(now: now, calendar: calendar)
        return loadEnvelope().windows.first { window in
            window.endedAt == nil
                && ConsistencyLockCalendar.resolvedStart(of: window, calendar: calendar) <= calendar.startOfDay(for: now)
        }
    }

    func upsert(_ window: ConsistencyLockWindow) throws {
        var envelope = loadEnvelope()
        let cleaned = window.stamped(using: calendar)
        if let index = envelope.windows.firstIndex(where: { $0.id == cleaned.id }) {
            envelope.windows[index] = cleaned
        } else {
            envelope.windows.append(cleaned)
        }
        envelope.windows = ConsistencyLockCalendar.normalizedWindows(envelope.windows, calendar: calendar)
        try saveEnvelope(envelope)
    }

    func delete(id: UUID) throws {
        var envelope = loadEnvelope()
        let before = envelope.windows.count
        envelope.windows.removeAll { $0.id == id }
        guard envelope.windows.count != before else {
            throw ConsistencyLockStoreError.notFound
        }
        try saveEnvelope(envelope)
    }

    func replaceAll(_ windows: [ConsistencyLockWindow]) throws {
        var envelope = loadEnvelope()
        envelope.windows = ConsistencyLockCalendar.normalizedWindows(windows, calendar: calendar)
        try saveEnvelope(envelope)
    }

    func start(
        reason: ConsistencyLockReason,
        plannedEndDate: Date?,
        note: String?,
        now: Date,
        calendar: Calendar
    ) throws -> ConsistencyLockWindow {
        try expireElapsed(now: now, calendar: calendar)
        if activeLockIgnoringExpiry(asOf: now, calendar: calendar) != nil {
            throw ConsistencyLockStoreError.alreadyActive
        }
        let start = calendar.startOfDay(for: now)
        let planned = plannedEndDate.map { calendar.startOfDay(for: $0) }
        if let planned, planned < start {
            throw ConsistencyLockStoreError.invalidRange
        }
        let window = ConsistencyLockWindow(
            startDate: start,
            startedAt: now,
            plannedEndDate: planned,
            endedAt: nil,
            reason: reason,
            note: note,
            calendar: calendar
        ).stamped(using: calendar)
        var envelope = loadEnvelope()
        envelope.windows.append(window)
        try saveEnvelope(envelope)
        return window
    }

    func resume(now: Date, calendar: Calendar) throws -> ConsistencyLockWindow {
        try expireElapsed(now: now, calendar: calendar)
        var envelope = loadEnvelope()
        guard let index = envelope.windows.firstIndex(where: { $0.endedAt == nil }) else {
            throw ConsistencyLockStoreError.noActiveLock
        }
        envelope.windows[index].endedAt = now
        envelope.windows[index] = envelope.windows[index].stamped(using: calendar)
        try saveEnvelope(envelope)
        return envelope.windows[index]
    }

    @discardableResult
    func expireElapsed(now: Date, calendar: Calendar) throws -> [ConsistencyLockWindow] {
        var envelope = loadEnvelope()
        var changed = false
        let today = calendar.startOfDay(for: now)
        for index in envelope.windows.indices {
            guard envelope.windows[index].endedAt == nil,
                  let plannedDay = ConsistencyLockCalendar.resolvedPlannedEnd(
                    of: envelope.windows[index],
                    calendar: calendar
                  ) else {
                continue
            }
            if today > plannedDay {
                let expiry = calendar.date(byAdding: .day, value: 1, to: plannedDay) ?? plannedDay
                envelope.windows[index].endedAt = expiry
                envelope.windows[index] = envelope.windows[index].stamped(using: calendar)
                changed = true
            }
        }
        if changed {
            try saveEnvelope(envelope)
        }
        return envelope.windows
    }

    @discardableResult
    func autoResumeIfWorkoutLogged(
        completedWorkouts: [Date],
        now: Date,
        calendar: Calendar
    ) throws -> ConsistencyLockWindow? {
        try expireElapsed(now: now, calendar: calendar)
        guard var active = activeLockIgnoringExpiry(asOf: now, calendar: calendar) else {
            return nil
        }
        let startedAt = active.startedAt
        let laterWorkouts = completedWorkouts
            .filter { $0 > startedAt && $0 <= now }
            .sorted()
        guard let resumeAt = laterWorkouts.first else {
            return nil
        }
        var envelope = loadEnvelope()
        guard let index = envelope.windows.firstIndex(where: { $0.id == active.id }) else {
            return nil
        }
        envelope.windows[index].endedAt = calendar.startOfDay(for: resumeAt)
        envelope.windows[index] = envelope.windows[index].stamped(using: calendar)
        try saveEnvelope(envelope)
        active = envelope.windows[index]
        return active
    }

    func reconcile(
        completedWorkouts: [Date],
        now: Date,
        calendar: Calendar
    ) throws {
        try expireElapsed(now: now, calendar: calendar)
        _ = try autoResumeIfWorkoutLogged(
            completedWorkouts: completedWorkouts,
            now: now,
            calendar: calendar
        )
    }

    func clear() {
        defaults.removeObject(forKey: Self.storageKey)
    }

    private func activeLockIgnoringExpiry(asOf now: Date, calendar: Calendar) -> ConsistencyLockWindow? {
        loadEnvelope().windows.first { window in
            window.endedAt == nil
                && ConsistencyLockCalendar.resolvedStart(of: window, calendar: calendar) <= calendar.startOfDay(for: now)
        }
    }
}

final class InMemoryConsistencyLockStore: ConsistencyLockStore, @unchecked Sendable {
    private var envelope: ConsistencyLockEnvelopeV1
    private let calendar: Calendar

    init(
        windows: [ConsistencyLockWindow] = [],
        calendar: Calendar = .current
    ) {
        self.envelope = ConsistencyLockEnvelopeV1(windows: windows.map { $0.rehydrated(using: calendar) })
        self.calendar = calendar
    }

    func loadEnvelope() -> ConsistencyLockEnvelopeV1 { envelope }

    func saveEnvelope(_ envelope: ConsistencyLockEnvelopeV1) throws {
        var payload = envelope
        payload.schemaVersion = ConsistencyLockEnvelopeV1.currentSchemaVersion
        payload.windows = payload.windows.map { $0.preservingDayKeys(using: calendar) }
        self.envelope = payload
    }

    func loadAll() -> [ConsistencyLockWindow] {
        envelope.windows.sorted { $0.startDate > $1.startDate }
    }

    func reload() -> [ConsistencyLockWindow] { loadAll() }

    func activeLock(asOf now: Date, calendar: Calendar) -> ConsistencyLockWindow? {
        try? expireElapsed(now: now, calendar: calendar)
        return envelope.windows.first { window in
            window.endedAt == nil
                && ConsistencyLockCalendar.resolvedStart(of: window, calendar: calendar) <= calendar.startOfDay(for: now)
        }
    }

    func upsert(_ window: ConsistencyLockWindow) throws {
        var next = envelope
        let cleaned = window.stamped(using: calendar)
        if let index = next.windows.firstIndex(where: { $0.id == cleaned.id }) {
            next.windows[index] = cleaned
        } else {
            next.windows.append(cleaned)
        }
        next.windows = ConsistencyLockCalendar.normalizedWindows(next.windows, calendar: calendar)
        try saveEnvelope(next)
    }

    func delete(id: UUID) throws {
        let before = envelope.windows.count
        envelope.windows.removeAll { $0.id == id }
        guard envelope.windows.count != before else {
            throw ConsistencyLockStoreError.notFound
        }
    }

    func replaceAll(_ windows: [ConsistencyLockWindow]) throws {
        envelope.windows = ConsistencyLockCalendar.normalizedWindows(windows, calendar: calendar)
        envelope.schemaVersion = ConsistencyLockEnvelopeV1.currentSchemaVersion
    }

    func start(
        reason: ConsistencyLockReason,
        plannedEndDate: Date?,
        note: String?,
        now: Date,
        calendar: Calendar
    ) throws -> ConsistencyLockWindow {
        try expireElapsed(now: now, calendar: calendar)
        if envelope.windows.contains(where: { $0.endedAt == nil }) {
            throw ConsistencyLockStoreError.alreadyActive
        }
        let start = calendar.startOfDay(for: now)
        let planned = plannedEndDate.map { calendar.startOfDay(for: $0) }
        if let planned, planned < start {
            throw ConsistencyLockStoreError.invalidRange
        }
        let window = ConsistencyLockWindow(
            startDate: start,
            startedAt: now,
            plannedEndDate: planned,
            reason: reason,
            note: note,
            calendar: calendar
        ).stamped(using: calendar)
        envelope.windows.append(window)
        return window
    }

    func resume(now: Date, calendar: Calendar) throws -> ConsistencyLockWindow {
        try expireElapsed(now: now, calendar: calendar)
        guard let index = envelope.windows.firstIndex(where: { $0.endedAt == nil }) else {
            throw ConsistencyLockStoreError.noActiveLock
        }
        envelope.windows[index].endedAt = now
        envelope.windows[index] = envelope.windows[index].stamped(using: calendar)
        return envelope.windows[index]
    }

    @discardableResult
    func expireElapsed(now: Date, calendar: Calendar) throws -> [ConsistencyLockWindow] {
        let today = calendar.startOfDay(for: now)
        for index in envelope.windows.indices {
            guard envelope.windows[index].endedAt == nil,
                  let plannedDay = ConsistencyLockCalendar.resolvedPlannedEnd(
                    of: envelope.windows[index],
                    calendar: calendar
                  ) else {
                continue
            }
            if today > plannedDay {
                envelope.windows[index].endedAt = calendar.date(byAdding: .day, value: 1, to: plannedDay) ?? plannedDay
                envelope.windows[index] = envelope.windows[index].stamped(using: calendar)
            }
        }
        return envelope.windows
    }

    @discardableResult
    func autoResumeIfWorkoutLogged(
        completedWorkouts: [Date],
        now: Date,
        calendar: Calendar
    ) throws -> ConsistencyLockWindow? {
        try expireElapsed(now: now, calendar: calendar)
        guard let activeIndex = envelope.windows.firstIndex(where: { $0.endedAt == nil }) else {
            return nil
        }
        let startedAt = envelope.windows[activeIndex].startedAt
        let laterWorkouts = completedWorkouts
            .filter { $0 > startedAt && $0 <= now }
            .sorted()
        guard let resumeAt = laterWorkouts.first else {
            return nil
        }
        envelope.windows[activeIndex].endedAt = calendar.startOfDay(for: resumeAt)
        envelope.windows[activeIndex] = envelope.windows[activeIndex].stamped(using: calendar)
        return envelope.windows[activeIndex]
    }

    func reconcile(
        completedWorkouts: [Date],
        now: Date,
        calendar: Calendar
    ) throws {
        try expireElapsed(now: now, calendar: calendar)
        _ = try autoResumeIfWorkoutLogged(
            completedWorkouts: completedWorkouts,
            now: now,
            calendar: calendar
        )
    }

    func clear() {
        envelope = .empty
    }
}

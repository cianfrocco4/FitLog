//
//  ConsistencyLockStore.swift
//  FitLog
//
//  Protocol-backed CRUD for Consistency Lock pause windows.
//

import Foundation

protocol ConsistencyLockStore: Sendable {
    func loadAll() -> [ConsistencyLockWindow]
    func reload() -> [ConsistencyLockWindow]
    func loadEnvelope() -> ConsistencyLockEnvelopeV1
    func saveEnvelope(_ envelope: ConsistencyLockEnvelopeV1) throws
    func activeLock(asOf now: Date, calendar: Calendar) -> ConsistencyLockWindow?
    func upsert(_ window: ConsistencyLockWindow) throws
    func delete(id: UUID) throws
    func replaceAll(_ windows: [ConsistencyLockWindow]) throws
    func start(
        reason: ConsistencyLockReason,
        plannedEndDate: Date?,
        note: String?,
        now: Date,
        calendar: Calendar
    ) throws -> ConsistencyLockWindow
    func resume(now: Date, calendar: Calendar) throws -> ConsistencyLockWindow
    @discardableResult
    func expireElapsed(now: Date, calendar: Calendar) throws -> [ConsistencyLockWindow]
    @discardableResult
    func autoResumeIfWorkoutLogged(
        completedWorkoutDays: Set<Date>,
        now: Date,
        calendar: Calendar
    ) throws -> ConsistencyLockWindow?
    func reconcile(
        completedWorkoutDays: Set<Date>,
        now: Date,
        calendar: Calendar
    ) throws
    func clear()
}

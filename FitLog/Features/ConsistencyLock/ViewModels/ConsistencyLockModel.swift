//
//  ConsistencyLockModel.swift
//  FitLog
//

import Foundation
import Observation

@Observable
@MainActor
final class ConsistencyLockModel {
    private(set) var windows: [ConsistencyLockWindow]
    private(set) var lastErrorMessage: String?

    private let store: any ConsistencyLockStore
    private let calendar: Calendar

    init(
        store: any ConsistencyLockStore = UserDefaultsConsistencyLockStore(),
        calendar: Calendar = .current
    ) {
        self.store = store
        self.calendar = calendar
        self.windows = store.loadAll()
        reload()
    }

    var activeLock: ConsistencyLockWindow? {
        windows.first { $0.endedAt == nil }
    }

    var history: [ConsistencyLockWindow] {
        windows.filter { $0.endedAt != nil }
    }

    func reload(now: Date = Date()) {
        try? store.expireElapsed(now: now, calendar: calendar)
        windows = store.loadAll()
        lastErrorMessage = nil
    }

    func reconcile(completedWorkoutDays: Set<Date>, now: Date = Date()) {
        try? store.reconcile(
            completedWorkoutDays: completedWorkoutDays,
            now: now,
            calendar: calendar
        )
        windows = store.loadAll()
    }

    func start(
        reason: ConsistencyLockReason,
        plannedEndDate: Date?,
        note: String?,
        now: Date = Date()
    ) {
        do {
            _ = try store.start(
                reason: reason,
                plannedEndDate: plannedEndDate,
                note: note,
                now: now,
                calendar: calendar
            )
            windows = store.loadAll()
            lastErrorMessage = nil
        } catch {
            lastErrorMessage = "Could not start Consistency Lock."
        }
    }

    func resume(now: Date = Date()) {
        do {
            _ = try store.resume(now: now, calendar: calendar)
            windows = store.loadAll()
            lastErrorMessage = nil
        } catch {
            lastErrorMessage = "Could not resume training."
        }
    }

    func delete(id: UUID) {
        do {
            try store.delete(id: id)
            windows = store.loadAll()
            lastErrorMessage = nil
        } catch {
            lastErrorMessage = "Could not delete that pause."
        }
    }
}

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
    private let calendarOverride: Calendar?

    init(
        store: any ConsistencyLockStore = UserDefaultsConsistencyLockStore(),
        calendar: Calendar? = nil
    ) {
        self.store = store
        self.calendarOverride = calendar
        self.windows = store.loadAll()
        reload()
    }

    private var calendar: Calendar {
        calendarOverride ?? Calendar.autoupdatingCurrent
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

    func reconcile(completedWorkouts: [Date], now: Date = Date()) {
        try? store.reconcile(
            completedWorkouts: completedWorkouts,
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

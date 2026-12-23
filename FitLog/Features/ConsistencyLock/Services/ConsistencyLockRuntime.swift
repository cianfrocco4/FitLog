//
//  ConsistencyLockRuntime.swift
//  FitLog
//
//  Shared reconcile + window snapshot used by streak engines.
//

import Foundation

enum ConsistencyLockRuntime {
    static func store(
        defaults: UserDefaults = .standard
    ) -> UserDefaultsConsistencyLockStore {
        UserDefaultsConsistencyLockStore(defaults: defaults)
    }

    static func reconciledWindows(
        completedWorkouts: [Date],
        now: Date = Date(),
        calendar: Calendar = .current,
        store: any ConsistencyLockStore = UserDefaultsConsistencyLockStore()
    ) -> [ConsistencyLockWindow] {
        try? store.reconcile(
            completedWorkouts: completedWorkouts,
            now: now,
            calendar: calendar
        )
        return store.loadAll()
    }

    static func trainedDays(
        from sessions: [WorkoutSession],
        calendar: Calendar = .current
    ) -> Set<Date> {
        Set(
            sessions
                .filter(\.isCompleted)
                .map { calendar.startOfDay(for: $0.endTime ?? $0.startTime) }
        )
    }

    static func completedWorkoutTimes(from sessions: [WorkoutSession]) -> [Date] {
        sessions
            .filter(\.isCompleted)
            .map { $0.endTime ?? $0.startTime }
    }

    /// Live logger protection after expiry and workout auto-resume.
    /// Bare `reload()` leaves elapsed pauses looking active.
    struct LiveProgressionProtection: Equatable {
        var lockActive: Bool
        var shortPlannedBreak: Bool
        var windows: [ConsistencyLockWindow]

        var suppressesComeback: Bool { lockActive }
    }

    static func liveProgressionProtection(
        completedWorkouts: [Date],
        lastPerformed: Date?,
        now: Date = Date(),
        calendar: Calendar = .current,
        store: any ConsistencyLockStore = UserDefaultsConsistencyLockStore()
    ) -> LiveProgressionProtection {
        try? store.reconcile(
            completedWorkouts: completedWorkouts,
            now: now,
            calendar: calendar
        )
        let windows = store.loadAll()
        let lockActive = store.activeLock(asOf: now, calendar: calendar) != nil
        let shortPlannedBreak = ConsistencyLockProgressionPolicy.isShortPlannedBreak(
            windows: windows,
            lastPerformed: lastPerformed,
            now: now,
            calendar: calendar
        )
        return LiveProgressionProtection(
            lockActive: lockActive,
            shortPlannedBreak: shortPlannedBreak,
            windows: windows
        )
    }
}

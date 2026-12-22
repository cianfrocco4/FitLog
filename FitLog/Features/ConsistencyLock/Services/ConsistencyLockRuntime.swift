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
        completedWorkoutDays: Set<Date>,
        now: Date = Date(),
        calendar: Calendar = .current,
        store: any ConsistencyLockStore = UserDefaultsConsistencyLockStore()
    ) -> [ConsistencyLockWindow] {
        try? store.reconcile(
            completedWorkoutDays: completedWorkoutDays,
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
}

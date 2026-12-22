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
}

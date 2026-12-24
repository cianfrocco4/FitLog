//
//  UserDefaultsConsistencyLockPromptStore.swift
//  FitLog
//
//  Persists Consistency Lock prompt dismissal for the current missed-day window.
//

import Foundation

final class UserDefaultsConsistencyLockPromptStore: @unchecked Sendable {
    static let storageKey = "fitlog.consistencyLock.promptDismissal.v1"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func dismissedDayKeys() -> Set<String>? {
        guard let stored = defaults.array(forKey: Self.storageKey) as? [String] else {
            return nil
        }
        return Set(stored)
    }

    func dismiss(dayKeys: [String]) {
        defaults.set(Array(Set(dayKeys)).sorted(), forKey: Self.storageKey)
    }

    func clearIfResolved(missedDayKeys: [String]) {
        if missedDayKeys.count < ConsistencyLockPromptPolicy.missedDayThreshold {
            clear()
        }
    }

    func clear() {
        defaults.removeObject(forKey: Self.storageKey)
    }
}

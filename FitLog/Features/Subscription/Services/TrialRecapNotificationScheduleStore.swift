//
//  TrialRecapNotificationScheduleStore.swift
//  FitLog
//
//  Once-per-trial Day-12 reminder tracking. Keys match the recap window stamp.
//  No user ids or other PII are stored.
//

import Foundation

@MainActor
final class TrialRecapNotificationScheduleStore {
    static let storageKey = "fitlog.trial.recap.notification.v1"
    static let shared = TrialRecapNotificationScheduleStore()

    private let defaults: UserDefaults
    private let keyLimit: Int

    init(defaults: UserDefaults = .standard, keyLimit: Int = 8) {
        self.defaults = defaults
        self.keyLimit = max(1, keyLimit)
    }

    func hasScheduled(productID: String, expirationDate: Date) -> Bool {
        hasScheduled(dedupeKey: TrialRecapDedupeKey.make(productID: productID, expirationDate: expirationDate))
    }

    func hasScheduled(dedupeKey: String) -> Bool {
        scheduledKeys().contains(dedupeKey)
    }

    func markScheduled(productID: String, expirationDate: Date) {
        markScheduled(dedupeKey: TrialRecapDedupeKey.make(productID: productID, expirationDate: expirationDate))
    }

    func markScheduled(dedupeKey: String) {
        var keys = scheduledKeys()
        guard !keys.contains(dedupeKey) else { return }
        keys.append(dedupeKey)
        let overflow = keys.count - keyLimit
        if overflow > 0 {
            keys.removeFirst(overflow)
        }
        defaults.set(keys, forKey: Self.storageKey)
    }

    func clearScheduled(productID: String, expirationDate: Date) {
        clearScheduled(dedupeKey: TrialRecapDedupeKey.make(productID: productID, expirationDate: expirationDate))
    }

    func clearScheduled(dedupeKey: String) {
        let keys = scheduledKeys().filter { $0 != dedupeKey }
        defaults.set(keys, forKey: Self.storageKey)
    }

    /// Drops every Day-12 schedule marker. Used when the reminder is cleared
    /// because the current snapshot is inactive, converted, or otherwise ineligible.
    func clearAllScheduled() {
        defaults.removeObject(forKey: Self.storageKey)
    }

    static func resetAll(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }

    private func scheduledKeys() -> [String] {
        defaults.stringArray(forKey: Self.storageKey) ?? []
    }
}

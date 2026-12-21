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
    static let deliveredStorageKey = "fitlog.trial.recap.notification.delivered.v1"
    static let lastScheduledKeyStorageKey = "fitlog.trial.recap.notification.last.v1"
    static let lastFireDateStorageKey = "fitlog.trial.recap.notification.fire.v1"
    static let shared = TrialRecapNotificationScheduleStore()

    private let defaults: UserDefaults
    private let keyLimit: Int

    init(defaults: UserDefaults = .standard, keyLimit: Int = 8) {
        self.defaults = defaults
        self.keyLimit = max(1, keyLimit)
    }

    var lastScheduledKey: String? {
        defaults.string(forKey: Self.lastScheduledKeyStorageKey)
    }

    var lastFireDate: Date? {
        let interval = defaults.double(forKey: Self.lastFireDateStorageKey)
        guard interval > 0 else { return nil }
        return Date(timeIntervalSince1970: interval)
    }

    func hasScheduled(productID: String, expirationDate: Date) -> Bool {
        hasScheduled(dedupeKey: TrialRecapDedupeKey.make(productID: productID, expirationDate: expirationDate))
    }

    func hasScheduled(dedupeKey: String) -> Bool {
        scheduledKeys().contains(dedupeKey)
    }

    func hasDelivered(productID: String, expirationDate: Date) -> Bool {
        hasDelivered(dedupeKey: TrialRecapDedupeKey.make(productID: productID, expirationDate: expirationDate))
    }

    func hasDelivered(dedupeKey: String) -> Bool {
        deliveredKeys().contains(dedupeKey)
    }

    func markScheduled(productID: String, expirationDate: Date, fireDate: Date) {
        markScheduled(
            dedupeKey: TrialRecapDedupeKey.make(productID: productID, expirationDate: expirationDate),
            fireDate: fireDate
        )
    }

    func markScheduled(dedupeKey: String, fireDate: Date) {
        var keys = scheduledKeys()
        if !keys.contains(dedupeKey) {
            keys.append(dedupeKey)
            trim(&keys)
            defaults.set(keys, forKey: Self.storageKey)
        }
        defaults.set(dedupeKey, forKey: Self.lastScheduledKeyStorageKey)
        defaults.set(fireDate.timeIntervalSince1970, forKey: Self.lastFireDateStorageKey)
    }

    func markDelivered(dedupeKey: String) {
        var keys = deliveredKeys()
        guard !keys.contains(dedupeKey) else { return }
        keys.append(dedupeKey)
        trim(&keys)
        defaults.set(keys, forKey: Self.deliveredStorageKey)
    }

    /// If the last reminder's fire time has passed, treat it as delivered even
    /// after the user dismisses it from Notification Center.
    func markDeliveredIfFireDatePassed(now: Date) {
        guard let lastKey = lastScheduledKey, let fireDate = lastFireDate, now >= fireDate else { return }
        markDelivered(dedupeKey: lastKey)
    }

    /// Drops pending schedule markers. Delivered tokens stay so a reminder that
    /// already fired is not scheduled again for the same trial window.
    func clearAllScheduled() {
        defaults.removeObject(forKey: Self.storageKey)
        defaults.removeObject(forKey: Self.lastScheduledKeyStorageKey)
        defaults.removeObject(forKey: Self.lastFireDateStorageKey)
    }

    static func resetAll(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
        defaults.removeObject(forKey: deliveredStorageKey)
        defaults.removeObject(forKey: lastScheduledKeyStorageKey)
        defaults.removeObject(forKey: lastFireDateStorageKey)
    }

    private func scheduledKeys() -> [String] {
        defaults.stringArray(forKey: Self.storageKey) ?? []
    }

    private func deliveredKeys() -> [String] {
        defaults.stringArray(forKey: Self.deliveredStorageKey) ?? []
    }

    private func trim(_ keys: inout [String]) {
        let overflow = keys.count - keyLimit
        if overflow > 0 {
            keys.removeFirst(overflow)
        }
    }
}

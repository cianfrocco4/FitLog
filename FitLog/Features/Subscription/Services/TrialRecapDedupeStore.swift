//
//  TrialRecapDedupeStore.swift
//  FitLog
//
//  Once-per-trial recap tracking. Keys are catalog product tokens plus a trial
//  expiration stamp. No user ids or other PII are stored.
//

import Foundation

@MainActor
final class TrialRecapDedupeStore {
    static let storageKey = "fitlog.trial.recap.shown.v1"
    static let shared = TrialRecapDedupeStore()

    private let defaults: UserDefaults
    private let keyLimit: Int

    init(defaults: UserDefaults = .standard, keyLimit: Int = 8) {
        self.defaults = defaults
        self.keyLimit = max(1, keyLimit)
    }

    func hasShown(productID: String, expirationDate: Date) -> Bool {
        shownKeys().contains(TrialRecapDedupeKey.make(productID: productID, expirationDate: expirationDate))
    }

    func hasShown(dedupeKey: String) -> Bool {
        shownKeys().contains(dedupeKey)
    }

    func markShown(productID: String, expirationDate: Date) {
        markShown(dedupeKey: TrialRecapDedupeKey.make(productID: productID, expirationDate: expirationDate))
    }

    func markShown(dedupeKey: String) {
        var keys = shownKeys()
        guard !keys.contains(dedupeKey) else { return }
        keys.append(dedupeKey)
        let overflow = keys.count - keyLimit
        if overflow > 0 {
            keys.removeFirst(overflow)
        }
        defaults.set(keys, forKey: Self.storageKey)
    }

    static func resetAll(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }

    private func shownKeys() -> [String] {
        defaults.stringArray(forKey: Self.storageKey) ?? []
    }
}

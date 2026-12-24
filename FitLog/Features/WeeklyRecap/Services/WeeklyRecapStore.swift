//
//  WeeklyRecapStore.swift
//  FitLog
//
//  UserDefaults persistence for weekly recap seen / dismissed state, keyed by
//  ISO week. Schema V6 stays untouched.
//

import Foundation

struct WeeklyRecapRecord: Codable, Equatable, Sendable {
    var weekKey: String
    var seen: Bool
    var dismissed: Bool
}

protocol WeeklyRecapStoring {
    func record(for weekKey: String) -> WeeklyRecapRecord?
    func isSeen(weekKey: String) -> Bool
    func isDismissed(weekKey: String) -> Bool
    func markSeen(weekKey: String)
    func markDismissed(weekKey: String)
    func clear()
}

struct UserDefaultsWeeklyRecapStore: WeeklyRecapStoring {
    static let storageKey = "fitlog.weeklyRecap.v1"

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func record(for weekKey: String) -> WeeklyRecapRecord? {
        loadAll()[weekKey]
    }

    func isSeen(weekKey: String) -> Bool {
        record(for: weekKey)?.seen == true
    }

    func isDismissed(weekKey: String) -> Bool {
        record(for: weekKey)?.dismissed == true
    }

    func markSeen(weekKey: String) {
        var next = record(for: weekKey) ?? WeeklyRecapRecord(weekKey: weekKey, seen: false, dismissed: false)
        next.seen = true
        save(next)
    }

    func markDismissed(weekKey: String) {
        var next = record(for: weekKey) ?? WeeklyRecapRecord(weekKey: weekKey, seen: false, dismissed: false)
        next.seen = true
        next.dismissed = true
        save(next)
    }

    func clear() {
        defaults.removeObject(forKey: Self.storageKey)
    }

    private func loadAll() -> [String: WeeklyRecapRecord] {
        guard let data = defaults.data(forKey: Self.storageKey) else { return [:] }
        return (try? decoder.decode([String: WeeklyRecapRecord].self, from: data)) ?? [:]
    }

    private func save(_ record: WeeklyRecapRecord) {
        var all = loadAll()
        all[record.weekKey] = record
        guard let data = try? encoder.encode(all) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }
}

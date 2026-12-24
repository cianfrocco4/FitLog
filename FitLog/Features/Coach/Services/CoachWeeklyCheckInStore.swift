//
//  CoachWeeklyCheckInStore.swift
//  FitLog
//
//  UserDefaults persistence for weekly check-in dismiss / apply, keyed by ISO week.
//  Schema V6 stays untouched.
//

import Foundation

protocol CoachWeeklyCheckInStoring: Sendable {
    func record(for weekKey: String) -> CoachWeeklyCheckInRecord?
    func isSettled(weekKey: String) -> Bool
    func markDismissed(weekKey: String)
    func markApplied(weekKey: String)
}

struct UserDefaultsCoachWeeklyCheckInStore: CoachWeeklyCheckInStoring {
    static let storageKey = "fitlog.coach.weeklyCheckIn.v1"

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func record(for weekKey: String) -> CoachWeeklyCheckInRecord? {
        loadAll()[weekKey]
    }

    func isSettled(weekKey: String) -> Bool {
        record(for: weekKey) != nil
    }

    func markDismissed(weekKey: String) {
        save(CoachWeeklyCheckInRecord(weekKey: weekKey, status: .dismissed))
    }

    func markApplied(weekKey: String) {
        save(CoachWeeklyCheckInRecord(weekKey: weekKey, status: .applied))
    }

    private func loadAll() -> [String: CoachWeeklyCheckInRecord] {
        guard let data = defaults.data(forKey: Self.storageKey) else { return [:] }
        return (try? decoder.decode([String: CoachWeeklyCheckInRecord].self, from: data)) ?? [:]
    }

    private func save(_ record: CoachWeeklyCheckInRecord) {
        var all = loadAll()
        all[record.weekKey] = record
        guard let data = try? encoder.encode(all) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }
}

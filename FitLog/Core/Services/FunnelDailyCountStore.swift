//
//  FunnelDailyCountStore.swift
//  FitLog
//
//  UserDefaults sidecar for daily paywall funnel counts. Not SwiftData.
//

import Foundation

@MainActor
final class FunnelDailyCountStore {
    static let storageKey = "fitlog.analytics.funnel.daily.v1"
    static let lastSuccessDayKey = "fitlog.analytics.funnel.daily.lastSuccessUTCDay"
    static let nextRetryAtKey = "fitlog.analytics.funnel.daily.nextRetryAt"
    static let failureCountKey = "fitlog.analytics.funnel.daily.failureCount"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    static func resetAll(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
        defaults.removeObject(forKey: lastSuccessDayKey)
        defaults.removeObject(forKey: nextRetryAtKey)
        defaults.removeObject(forKey: failureCountKey)
    }

    var aggregator: FunnelDailyAggregator {
        load().aggregator
    }

    func record(
        event: AnalyticsEvent,
        properties: [String: String],
        now: Date,
        appVersion: String = FunnelCountsAppVersion.current()
    ) {
        var persisted = load()
        guard persisted.aggregator.record(event: event, properties: properties, now: now) else { return }
        let day = FunnelDailyAggregator.utcDayString(for: now)
        if persisted.appVersions[day] == nil {
            persisted.appVersions[day] = FunnelCountsAppVersion.coarse(from: appVersion)
        }
        pruneAppVersions(&persisted)
        save(persisted)
    }

    func completedPayloads(now: Date, fallbackAppVersion: String) -> [FunnelCountsUploadPayload] {
        let persisted = load()
        let snapshot = persisted.aggregator
        let fallback = FunnelCountsAppVersion.coarse(from: fallbackAppVersion)
        return snapshot.completedDays(now: now).compactMap { day in
            let counts = snapshot.counts(for: day)
            guard !counts.isEmpty else { return nil }
            let version = persisted.appVersions[day] ?? fallback
            return FunnelCountsUploadPayload(day: day, appVersion: version, counts: counts)
        }
    }

    func remove(day: String) {
        var persisted = load()
        persisted.aggregator.remove(day: day)
        persisted.appVersions.removeValue(forKey: day)
        save(persisted)
    }

    func storedAppVersion(for day: String) -> String? {
        load().appVersions[day]
    }

    var lastSuccessUTCDay: String? {
        defaults.string(forKey: Self.lastSuccessDayKey)
    }

    func markUploadSucceeded(today: String) {
        defaults.set(today, forKey: Self.lastSuccessDayKey)
        defaults.removeObject(forKey: Self.nextRetryAtKey)
        defaults.set(0, forKey: Self.failureCountKey)
    }

    var nextRetryAt: Date? {
        let interval = defaults.double(forKey: Self.nextRetryAtKey)
        guard interval > 0 else { return nil }
        return Date(timeIntervalSince1970: interval)
    }

    var failureCount: Int {
        defaults.integer(forKey: Self.failureCountKey)
    }

    func markUploadFailed(now: Date) {
        let failures = failureCount + 1
        defaults.set(failures, forKey: Self.failureCountKey)
        let delay = Self.backoffSeconds(failureCount: failures)
        defaults.set(now.addingTimeInterval(delay).timeIntervalSince1970, forKey: Self.nextRetryAtKey)
    }

    /// True when a successful upload already finished for this UTC day.
    func hasSucceededToday(now: Date) -> Bool {
        lastSuccessUTCDay == FunnelDailyAggregator.utcDayString(for: now)
    }

    func isBackoffActive(now: Date) -> Bool {
        guard let nextRetryAt else { return false }
        return now < nextRetryAt
    }

    static func backoffSeconds(failureCount: Int) -> TimeInterval {
        let capped = min(max(failureCount, 1), 6)
        return TimeInterval(min(3_600, 30 * (1 << (capped - 1))))
    }

    private struct PersistedState {
        var aggregator: FunnelDailyAggregator
        var appVersions: [String: String]
    }

    private struct StoredPayload: Codable {
        var days: [String: [String: Int]]
        var appVersions: [String: String]
    }

    private func load() -> PersistedState {
        guard let data = defaults.data(forKey: Self.storageKey) else {
            return PersistedState(aggregator: FunnelDailyAggregator(), appVersions: [:])
        }
        if let stored = try? JSONDecoder().decode(StoredPayload.self, from: data) {
            return PersistedState(
                aggregator: FunnelDailyAggregator(days: filteredDays(stored.days)),
                appVersions: stored.appVersions
            )
        }
        do {
            let decoded = try JSONDecoder().decode([String: [String: Int]].self, from: data)
            return PersistedState(
                aggregator: FunnelDailyAggregator(days: filteredDays(decoded)),
                appVersions: [:]
            )
        } catch {
            return PersistedState(aggregator: FunnelDailyAggregator(), appVersions: [:])
        }
    }

    private func filteredDays(_ days: [String: [String: Int]]) -> [String: [String: Int]] {
        days.mapValues { bucket in
            bucket.filter { FunnelDailyCountKey.isAllowed($0.key) }
                .mapValues { min(FunnelDailyAggregator.maxCountPerKey, max(0, $0)) }
        }
    }

    private func pruneAppVersions(_ persisted: inout PersistedState) {
        let retained = Set(persisted.aggregator.days.keys)
        persisted.appVersions = persisted.appVersions.filter { retained.contains($0.key) }
    }

    private func save(_ persisted: PersistedState) {
        let payload = StoredPayload(days: persisted.aggregator.days, appVersions: persisted.appVersions)
        guard let data = try? JSONEncoder().encode(payload) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }
}

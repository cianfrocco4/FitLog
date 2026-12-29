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
    static let versionsKey = "fitlog.analytics.funnel.daily.versions.v1"
    static let lastSuccessDayKey = "fitlog.analytics.funnel.daily.lastSuccessUTCDay"
    static let nextRetryAtKey = "fitlog.analytics.funnel.daily.nextRetryAt"
    static let failureCountKey = "fitlog.analytics.funnel.daily.failureCount"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    static func resetAll(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
        defaults.removeObject(forKey: versionsKey)
        defaults.removeObject(forKey: lastSuccessDayKey)
        defaults.removeObject(forKey: nextRetryAtKey)
        defaults.removeObject(forKey: failureCountKey)
    }

    var aggregator: FunnelDailyAggregator {
        load()
    }

    func record(
        event: AnalyticsEvent,
        properties: [String: String],
        now: Date,
        appVersion: String = FunnelCountsAppVersion.current()
    ) {
        var next = load()
        guard next.record(event: event, properties: properties, now: now) else { return }
        save(next)
        rememberVersion(FunnelCountsAppVersion.coarse(from: appVersion), for: FunnelDailyAggregator.utcDayString(for: now))
    }

    func completedPayloads(now: Date, fallbackAppVersion: String) -> [FunnelCountsUploadPayload] {
        let snapshot = load()
        let versions = loadVersions()
        let fallback = FunnelCountsAppVersion.coarse(from: fallbackAppVersion)
        return snapshot.completedDays(now: now).compactMap { day in
            let counts = snapshot.counts(for: day)
            guard !counts.isEmpty else { return nil }
            let version = versions[day] ?? fallback
            return FunnelCountsUploadPayload(day: day, appVersion: version, counts: counts)
        }
    }

    func remove(day: String) {
        var next = load()
        next.remove(day: day)
        save(next)
        var versions = loadVersions()
        versions.removeValue(forKey: day)
        saveVersions(versions)
    }

    func storedAppVersion(for day: String) -> String? {
        loadVersions()[day]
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

    private func load() -> FunnelDailyAggregator {
        guard let data = defaults.data(forKey: Self.storageKey) else {
            return FunnelDailyAggregator()
        }
        do {
            let decoded = try JSONDecoder().decode([String: [String: Int]].self, from: data)
            let filtered = decoded.mapValues { bucket in
                bucket.filter { FunnelDailyCountKey.isAllowed($0.key) }
                    .mapValues { min(FunnelDailyAggregator.maxCountPerKey, max(0, $0)) }
            }
            return FunnelDailyAggregator(days: filtered)
        } catch {
            return FunnelDailyAggregator()
        }
    }

    private func save(_ aggregator: FunnelDailyAggregator) {
        guard let data = try? JSONEncoder().encode(aggregator.days) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }

    private func rememberVersion(_ version: String, for day: String) {
        var versions = loadVersions()
        if versions[day] == nil {
            versions[day] = version
            saveVersions(versions)
        }
    }

    private func loadVersions() -> [String: String] {
        guard let data = defaults.data(forKey: Self.versionsKey) else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }

    private func saveVersions(_ versions: [String: String]) {
        guard let data = try? JSONEncoder().encode(versions) else { return }
        defaults.set(data, forKey: Self.versionsKey)
    }
}

//
//  FunnelCountsUploaderTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
@MainActor
struct FunnelCountsUploaderTests {

    @Test func uploadsCompletedDaysOnly_oncePerDay_andDeletesOnSuccess() async throws {
        let harness = makeHarness(now: utcDate(year: 2026, month: 12, day: 29, hour: 8))
        defer { harness.destroy() }

        harness.store.record(
            event: .paywallShown,
            properties: [:],
            now: utcDate(year: 2026, month: 12, day: 28, hour: 10)
        )
        harness.store.record(
            event: .purchaseStarted,
            properties: [:],
            now: utcDate(year: 2026, month: 12, day: 29, hour: 7)
        )

        #expect(await harness.uploader.uploadIfNeeded())
        #expect(harness.transport.posted.map(\.day) == ["2026-12-28"])
        #expect(harness.transport.posted.first?.appVersion == "1.6")
        #expect(harness.store.aggregator.counts(for: "2026-12-28").isEmpty)
        #expect(harness.store.aggregator.counts(for: "2026-12-29")["purchase_started"] == 1)

        #expect(await harness.uploader.uploadIfNeeded() == false)
        #expect(harness.transport.posted.count == 1)
    }

    @Test func keepsCompletedDayWhenUploadFails() async throws {
        let harness = makeHarness(now: utcDate(year: 2026, month: 12, day: 29, hour: 9))
        defer { harness.destroy() }
        harness.transport.shouldFail = true
        harness.store.record(
            event: .trialStarted,
            properties: [:],
            now: utcDate(year: 2026, month: 12, day: 28, hour: 18)
        )

        #expect(await harness.uploader.uploadIfNeeded() == false)
        #expect(harness.store.aggregator.counts(for: "2026-12-28")["trial_started"] == 1)
        #expect(harness.store.hasSucceededToday(now: harness.clock.date) == false)
        #expect(harness.store.isBackoffActive(now: harness.clock.date))
    }

    @Test func doesNotUploadToday() async {
        let harness = makeHarness(now: utcDate(year: 2026, month: 12, day: 29, hour: 11))
        defer { harness.destroy() }
        harness.store.record(
            event: .paywallShown,
            properties: [:],
            now: harness.clock.date
        )
        #expect(await harness.uploader.uploadIfNeeded() == false)
        #expect(harness.transport.posted.isEmpty)
        #expect(harness.store.aggregator.counts(for: "2026-12-29")["paywall_shown"] == 1)
    }

    @Test func completedDayKeepsTheVersionRecordedThatDay() async {
        let harness = makeHarness(now: utcDate(year: 2026, month: 12, day: 29, hour: 8))
        defer { harness.destroy() }
        harness.store.record(
            event: .paywallShown,
            properties: [:],
            now: utcDate(year: 2026, month: 12, day: 28, hour: 10),
            appVersion: "1.5"
        )
        #expect(harness.store.storedAppVersion(for: "2026-12-28") == "1.5")
        let payloads = harness.store.completedPayloads(now: harness.clock.date, fallbackAppVersion: "9.9")
        #expect(payloads.count == 1)
        #expect(payloads.first?.appVersion == "1.5")
        #expect(await harness.uploader.uploadIfNeeded())
        #expect(harness.transport.posted.first?.appVersion == "1.5")
    }

    private struct Harness {
        var suiteName: String
        var defaults: UserDefaults
        var clock: Clock
        var store: FunnelDailyCountStore
        var transport: RecordingTransport
        var uploader: FunnelCountsUploader

        func destroy() {
            defaults.removePersistentDomain(forName: suiteName)
        }
    }

    private final class Clock {
        var date: Date
        init(_ date: Date) { self.date = date }
    }

    private final class RecordingTransport: FunnelCountsTransport, @unchecked Sendable {
        var posted: [FunnelCountsUploadPayload] = []
        var shouldFail = false

        func post(_ payload: FunnelCountsUploadPayload) async throws {
            if shouldFail { throw FunnelCountsUploadError.transport }
            posted.append(payload)
        }
    }

    private func makeHarness(now: Date) -> Harness {
        let suiteName = "fitlog.tests.funnel.daily.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let clock = Clock(now)
        let store = FunnelDailyCountStore(defaults: defaults)
        let transport = RecordingTransport()
        let uploader = FunnelCountsUploader(
            store: store,
            transport: transport,
            now: { clock.date },
            appVersion: { "1.6" }
        )
        return Harness(
            suiteName: suiteName,
            defaults: defaults,
            clock: clock,
            store: store,
            transport: transport,
            uploader: uploader
        )
    }
}

private func utcDate(year: Int, month: Int, day: Int, hour: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
}

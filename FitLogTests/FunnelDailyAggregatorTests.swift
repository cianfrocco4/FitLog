//
//  FunnelDailyAggregatorTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct FunnelDailyAggregatorTests {

    @Test func counting_incrementsAllowlistedKeysOnTheUTCDay() {
        var aggregator = FunnelDailyAggregator()
        let morning = utcDate(year: 2026, month: 12, day: 28, hour: 1)
        let shownOnce = aggregator.record(event: .paywallShown, properties: [:], now: morning)
        let shownTwice = aggregator.record(event: .paywallShown, properties: [:], now: morning)
        let loaded = aggregator.record(
            event: .paywallProductsLoaded,
            properties: ["result": "both"],
            now: morning
        )
        let selected = aggregator.record(
            event: .paywallPlanSelected,
            properties: ["plan": "annual"],
            now: morning
        )
        #expect(shownOnce)
        #expect(shownTwice)
        #expect(loaded)
        #expect(selected)
        #expect(aggregator.counts(for: "2026-12-28")["paywall_shown"] == 2)
        #expect(aggregator.counts(for: "2026-12-28")["paywall_products_loaded:both"] == 1)
        #expect(aggregator.counts(for: "2026-12-28")["paywall_plan_selected:annual"] == 1)
    }

    @Test func dayRollover_keepsSeparateUTCBucketsAndHidesTodayFromCompletedDays() {
        var aggregator = FunnelDailyAggregator()
        let dayOne = utcDate(year: 2026, month: 12, day: 28, hour: 23)
        let dayTwo = utcDate(year: 2026, month: 12, day: 29, hour: 0)
        let started = aggregator.record(event: .purchaseStarted, properties: [:], now: dayOne)
        let pending = aggregator.record(event: .purchasePending, properties: [:], now: dayTwo)
        #expect(started)
        #expect(pending)
        #expect(aggregator.counts(for: "2026-12-28")["purchase_started"] == 1)
        #expect(aggregator.counts(for: "2026-12-29")["purchase_pending"] == 1)
        #expect(aggregator.completedDays(now: dayTwo) == ["2026-12-28"])
        #expect(aggregator.completedDays(now: dayOne).isEmpty)
    }

    @Test func allowlist_rejectsUnknownEventsAndValues() {
        var aggregator = FunnelDailyAggregator()
        let now = utcDate(year: 2026, month: 12, day: 28, hour: 12)
        let viewed = aggregator.record(event: .paywallViewed, properties: [:], now: now)
        let retry = aggregator.record(event: .paywallRetryTapped, properties: [:], now: now)
        let badResult = aggregator.record(
            event: .paywallProductsLoaded,
            properties: ["result": "maybe"],
            now: now
        )
        let badPlan = aggregator.record(
            event: .paywallPlanSelected,
            properties: ["plan": "lifetime"],
            now: now
        )
        let extra = aggregator.increment(key: "paywall_shown:extra", now: now)
        let userKey = aggregator.increment(key: "user_id", now: now)
        #expect(!viewed)
        #expect(!retry)
        #expect(!badResult)
        #expect(!badPlan)
        #expect(!extra)
        #expect(!userKey)
        #expect(aggregator.days.isEmpty)
        #expect(FunnelDailyCountKey.make(event: "paywall_shown", value: nil) == "paywall_shown")
        #expect(FunnelDailyCountKey.make(event: "unknown_event", value: nil) == nil)
        #expect(FunnelDailyCountKey.isAllowed("paywall_products_loaded:error"))
        #expect(!FunnelDailyCountKey.isAllowed("paywall_products_loaded:maybe"))
    }

    @Test func uploadPayload_containsOnlyAllowedKeysAndNoIdentifiers() throws {
        let payload = FunnelCountsUploadPayload(
            day: "2026-12-28",
            appVersion: "1.6",
            counts: [
                "paywall_shown": 4,
                "paywall_products_loaded:partial": 1,
                "purchase_started": 2,
                "trial_started": 0
            ]
        )
        let json = try payload.jsonText()
        let object = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        #expect(Set(object.keys) == FunnelCountsUploadPayload.allowedTopLevelKeys)
        #expect(object["day"] as? String == "2026-12-28")
        #expect(object["app_version"] as? String == "1.6")
        let counts = try #require(object["counts"] as? [String: Int])
        #expect(Set(counts.keys).isSubset(of: FunnelDailyCountKey.allAllowed))

        let snapshot = """
        {"app_version":"1.6","counts":{"paywall_products_loaded:partial":1,"paywall_shown":4,"purchase_started":2,"trial_started":0},"day":"2026-12-28"}
        """
        #expect(json == snapshot)

        let haystack = json.lowercased()
        let identifierNeedles = [
            "uuid",
            "appuserid",
            "app_user",
            "idfv",
            "idfa",
            "attest",
            "install",
            "receipt",
            "device_id",
            "userid",
            "user_id"
        ]
        for needle in identifierNeedles {
            #expect(!haystack.contains(needle), "payload contained \(needle)")
        }
        let uuid = UUID().uuidString.lowercased()
        #expect(!haystack.contains(uuid))
        #expect(json.range(
            of: #"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"#,
            options: [.regularExpression, .caseInsensitive]
        ) == nil)
    }

    @Test func coarseAppVersion_dropsBuildAndPatch() {
        #expect(FunnelCountsAppVersion.coarse(from: "1.6") == "1.6")
        #expect(FunnelCountsAppVersion.coarse(from: "1.6.0") == "1.6")
        #expect(FunnelCountsAppVersion.coarse(from: "1.6 (12)") == "1.6")
    }
}

private func utcDate(year: Int, month: Int, day: Int, hour: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
}

//
//  FunnelAnalyticsTests.swift
//  FitLogTests
//

import Foundation
import StoreKit
import Testing
@testable import FitLog

@Suite
@MainActor
struct FunnelAnalyticsTests {

    @Test func funnelEventNames_matchTheSprintContract() {
        #expect(AnalyticsEvent.onboardingCompleted.rawValue == "onboarding_completed")
        #expect(AnalyticsEvent.workoutLogged.rawValue == "workout_logged")
        #expect(AnalyticsEvent.paywallViewed.rawValue == "paywall_viewed")
        #expect(AnalyticsEvent.trialStarted.rawValue == "trial_started")
        #expect(AnalyticsEvent.reviewPromptShown.rawValue == "review_prompt_shown")
        #expect(AnalyticsEvent.paywallShown.rawValue == "paywall_shown")
        #expect(AnalyticsEvent.firstWorkoutLogged.rawValue == "first_workout_logged")
        #expect(FunnelStep.allCases.map(\.rawValue) == [
            "onboarding_completed",
            "workout_logged",
            "paywall_viewed",
            "trial_started",
            "review_prompt_shown"
        ])
    }

    @Test func fiveFunnelEvents_dispatchSanitizedPayloadsAndAggregate() throws {
        let harness = makeHarness()
        defer { harness.destroy() }
        let sessionA = UUID()
        let sessionB = UUID()
        let trialStart = utcDate(year: 2026, month: 8, day: 2, hour: 15)

        #expect(harness.service.trackOnboardingCompleted(path: .planWeek))
        #expect(harness.service.trackWorkoutLogged(sessionID: sessionA))
        #expect(harness.service.trackWorkoutLogged(sessionID: sessionB))
        #expect(harness.service.trackPaywallViewed(
            feature: "aiCoach",
            source: "post_workout",
            presentationID: "presentation-1"
        ))
        #expect(harness.service.trackTrialStarted(
            TrialStartDetector.makeObservation(
                productID: RevenueCatConfig.monthlyProductID,
                startedAt: trialStart,
                channel: .revenueCat
            )
        ))
        #expect(harness.service.trackReviewPromptShown(surface: "post_workout"))

        let names = harness.sink.events.map(\.event.rawValue)
        #expect(names == [
            "onboarding_completed",
            "workout_logged",
            "workout_logged",
            "paywall_viewed",
            "trial_started",
            "review_prompt_shown"
        ])
        #expect(harness.sink.properties(for: .onboardingCompleted) == [["count": "1", "path": "plan_week"]])
        #expect(harness.sink.properties(for: .workoutLogged) == [
            ["count": "1"],
            ["count": "2"]
        ])
        #expect(harness.sink.properties(for: .paywallViewed) == [[
            "count": "1",
            "feature": "aiCoach",
            "source": "post_workout"
        ]])
        #expect(harness.sink.properties(for: .trialStarted) == [["channel": "revenuecat", "count": "1"]])
        #expect(harness.sink.properties(for: .reviewPromptShown) == [["count": "1", "surface": "post_workout"]])

        let snapshot = harness.service.funnelSnapshot
        #expect(snapshot.reachedSteps == FunnelStep.allCases)
        #expect(snapshot.onboardingCompletedAt == harness.clock.date)
        #expect(snapshot.firstWorkoutLoggedAt == harness.clock.date)
        #expect(snapshot.lastWorkoutLoggedAt == harness.clock.date)
        #expect(snapshot.trialStartedAt == trialStart)
        #expect(snapshot.lastTrialChannel == "revenuecat")
        try assertSnapshotKeysAreCategorical(snapshot)
    }

    @Test func funnelProperties_dropPIIBeforeSinkAndDisk() throws {
        let harness = makeHarness()
        defer { harness.destroy() }
        let email = "user@example.com"
        let anonymous = "$RCAnonymousID:abc"
        let idfa = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
        let sessionID = UUID()

        harness.service.track(.onboardingCompleted, properties: [
            "path": "skip",
            "email": email,
            "user_id": "user-123",
            "appUserID": anonymous,
            "name": "Ada Lovelace",
            "idfa": idfa,
            "transaction_id": "1000001",
            "receipt": "base64receipt",
            "count": "999"
        ])
        harness.service.track(.workoutLogged, properties: [
            "email": email,
            "session_id": sessionID.uuidString
        ])
        #expect(harness.service.trackPaywallViewed(
            feature: "notAFeature",
            source: email,
            presentationID: "presentation-pii"
        ))
        #expect(harness.service.trackReviewPromptShown(surface: email))
        harness.service.track(.trialStarted, properties: [
            "channel": "revenuecat",
            "app_user_id": anonymous,
            "product_id": email
        ], dedupeViaTrialWith: nil)

        #expect(harness.sink.properties(for: .onboardingCompleted) == [["count": "1", "path": "skip"]])
        #expect(harness.sink.properties(for: .paywallViewed) == [["count": "1"]])
        #expect(harness.sink.properties(for: .reviewPromptShown) == [["count": "1"]])
        #expect(harness.sink.properties(for: .trialStarted).first?["channel"] == "revenuecat")
        #expect(harness.sink.properties(for: .trialStarted).first?["product_id"] == nil)
        #expect(harness.sink.properties(for: .trialStarted).first?["app_user_id"] == nil)

        let snapshotText = try jsonText(harness.service.funnelSnapshot)
        let persisted = try persistedText(harness.defaults)
        for secret in [email, anonymous, idfa, "Ada Lovelace", sessionID.uuidString, "1000001", "base64receipt"] {
            #expect(!snapshotText.contains(secret))
            #expect(!persisted.contains(secret))
        }
        #expect(!snapshotText.contains("workoutDedupeKeys"))
        #expect(!snapshotText.contains("trialDedupeKeys"))
        #expect(!snapshotText.localizedCaseInsensitiveContains("email"))
        #expect(!snapshotText.localizedCaseInsensitiveContains("user_id"))
        try assertSnapshotKeysAreCategorical(harness.service.funnelSnapshot)
    }

    @Test func onboarding_countsOnceUntilReset() {
        let harness = makeHarness()
        defer { harness.destroy() }
        let first = harness.clock.date
        #expect(harness.service.trackOnboardingCompleted(path: .skip))
        harness.clock.date = first.addingTimeInterval(60)
        #expect(!harness.service.trackOnboardingCompleted(path: .planWeek))
        #expect(harness.service.funnelSnapshot.onboardingCompletedCount == 1)
        #expect(harness.service.funnelSnapshot.onboardingPath == "skip")
        #expect(harness.service.funnelSnapshot.onboardingCompletedAt == first)
        #expect(harness.sink.events.filter { $0.event == .onboardingCompleted }.count == 1)

        FunnelAnalyticsStore.resetAll(defaults: harness.defaults)
        #expect(harness.service.funnelSnapshot == .empty)
        #expect(harness.service.trackOnboardingCompleted(path: .explore))
        #expect(harness.service.funnelSnapshot.onboardingCompletedCount == 1)
        #expect(harness.service.funnelSnapshot.onboardingPath == "explore")
    }

    @Test func workoutLogged_dedupesSameSessionAndOmitsTheIdentifier() throws {
        let harness = makeHarness(workoutKeyLimit: 2)
        defer { harness.destroy() }
        let first = UUID()
        let second = UUID()
        let third = UUID()
        let started = harness.clock.date

        #expect(harness.service.trackWorkoutLogged(sessionID: first))
        #expect(!harness.service.trackWorkoutLogged(sessionID: first))
        harness.clock.date = started.addingTimeInterval(120)
        #expect(harness.service.trackWorkoutLogged(sessionID: second))
        #expect(harness.service.trackWorkoutLogged(sessionID: third))

        #expect(harness.service.funnelSnapshot.workoutsLoggedCount == 3)
        #expect(harness.service.funnelSnapshot.firstWorkoutLoggedAt == started)
        #expect(harness.service.funnelSnapshot.lastWorkoutLoggedAt == harness.clock.date)
        #expect(harness.sink.events.filter { $0.event == .workoutLogged }.count == 3)
        #expect(!harness.service.trackWorkoutLogged(sessionID: third))

        let persisted = try persistedText(harness.defaults)
        #expect(!persisted.contains(first.uuidString))
        #expect(!persisted.contains(second.uuidString))
        #expect(!persisted.contains(third.uuidString))
        #expect(persisted.contains(FunnelDedupeKey.digest(third.uuidString)))

        struct Probe: Decodable {
            var workoutDedupeKeys: [String]
        }
        let data = try #require(harness.defaults.data(forKey: FunnelAnalyticsStore.storageKey))
        let probe = try JSONDecoder().decode(Probe.self, from: data)
        #expect(probe.workoutDedupeKeys.count == 2)
        #expect(probe.workoutDedupeKeys == [
            FunnelDedupeKey.digest(second.uuidString),
            FunnelDedupeKey.digest(third.uuidString)
        ])
    }

    @Test func paywallViewed_dedupesOnePresentationAndKeepsASecond() {
        let harness = makeHarness()
        defer { harness.destroy() }
        #expect(harness.service.trackPaywallViewed(
            feature: "aiCoach",
            source: "home_card",
            presentationID: "same"
        ))
        #expect(!harness.service.trackPaywallViewed(
            feature: "readinessTrends",
            source: "home_card",
            presentationID: "same"
        ))
        #expect(harness.service.trackPaywallViewed(
            feature: "readinessTrends",
            source: "readiness_detail_trends",
            presentationID: "next"
        ))
        #expect(harness.service.trackPaywallViewed(
            feature: "aiCoach",
            source: "post_workout",
            presentationID: "   "
        ))
        #expect(harness.service.trackPaywallViewed(
            feature: "aiCoach",
            source: "post_workout",
            presentationID: ""
        ))

        let snapshot = harness.service.funnelSnapshot
        #expect(snapshot.paywallViewedCount == 4)
        #expect(snapshot.lastPaywallFeature == "aiCoach")
        #expect(snapshot.lastPaywallSource == "post_workout")
        #expect(harness.sink.events.filter { $0.event == .paywallViewed }.count == 4)
    }

    @Test func paywallShown_staysASeparateEvent() {
        let harness = makeHarness()
        defer { harness.destroy() }
        harness.service.track(.paywallShown, properties: [
            "feature": "aiCoach",
            "source": "post_workout",
            "message": "user@example.com"
        ])
        #expect(harness.service.funnelSnapshot.paywallViewedCount == 0)
        #expect(harness.sink.events.count == 1)
        #expect(harness.sink.events[0].event == .paywallShown)
        #expect(harness.sink.events[0].properties["message"] == "user@example.com")
        #expect(harness.sink.events[0].properties["count"] == nil)
    }

    @Test func trialStarted_dedupesSharedStoreKitAndRevenueCatKey() {
        let harness = makeHarness()
        defer { harness.destroy() }
        let started = utcDate(year: 2026, month: 8, day: 2, hour: 9)
        let laterSameDay = utcDate(year: 2026, month: 8, day: 2, hour: 20)
        let nextDay = utcDate(year: 2026, month: 8, day: 3, hour: 1)
        let storeKit = TrialStartDetector.makeObservation(
            productID: RevenueCatConfig.monthlyProductID,
            startedAt: started,
            channel: .storeKit
        )
        let revenueCat = TrialStartDetector.makeObservation(
            productID: RevenueCatConfig.monthlyProductID,
            startedAt: laterSameDay,
            channel: .revenueCat
        )
        #expect(storeKit.dedupeKey == revenueCat.dedupeKey)

        #expect(harness.service.trackTrialStarted(storeKit))
        #expect(!harness.service.trackTrialStarted(revenueCat))
        let annual = TrialStartDetector.makeObservation(
            productID: RevenueCatConfig.annualProductID,
            startedAt: nextDay,
            channel: .revenueCat
        )
        #expect(harness.service.trackTrialStarted(annual))

        let snapshot = harness.service.funnelSnapshot
        #expect(snapshot.trialStartedCount == 2)
        #expect(snapshot.trialStartedAt == started)
        #expect(snapshot.lastTrialStartedAt == nextDay)
        #expect(snapshot.lastTrialChannel == "revenuecat")
        #expect(harness.sink.events.filter { $0.event == .trialStarted }.count == 2)
        let snapshotText = (try? jsonText(snapshot)) ?? ""
        #expect(!snapshotText.contains(RevenueCatConfig.monthlyProductID))
        #expect(!snapshotText.contains(RevenueCatConfig.annualProductID))
    }

    @Test func reviewPromptShown_countsEachRequestAndDropsUnsafeSurfaces() {
        let harness = makeHarness()
        defer { harness.destroy() }
        let first = harness.clock.date
        #expect(harness.service.trackReviewPromptShown(surface: "post_workout"))
        harness.clock.date = first.addingTimeInterval(30)
        #expect(harness.service.trackReviewPromptShown(surface: "user@example.com"))
        #expect(harness.service.trackReviewPromptShown(surface: UUID().uuidString))
        #expect(harness.service.trackReviewPromptShown(surface: "settings"))

        let snapshot = harness.service.funnelSnapshot
        #expect(snapshot.reviewPromptShownCount == 4)
        #expect(snapshot.firstReviewPromptShownAt == first)
        #expect(snapshot.lastReviewPromptShownAt == harness.clock.date)
        #expect(snapshot.lastReviewSurface == "settings")
        #expect(harness.sink.properties(for: .reviewPromptShown).map { $0["surface"] ?? "" } == [
            "post_workout",
            "",
            "",
            "settings"
        ])
    }

    @Test func unrelatedEvents_passThroughUnchanged() {
        let harness = makeHarness()
        defer { harness.destroy() }
        harness.service.track(.firstWorkoutLogged)
        harness.service.track(.purchaseCompleted)
        #expect(harness.service.funnelSnapshot == .empty)
        #expect(harness.sink.events.map(\.event) == [.firstWorkoutLogged, .purchaseCompleted])
        #expect(harness.sink.events[0].properties.isEmpty)
        #expect(harness.sink.events[1].properties.isEmpty)
    }

    @Test func readinessViewed_bucketsScoresBeforeTheSink() {
        let harness = makeHarness()
        defer { harness.destroy() }
        let samples = ["0", "44", "45", "64", "65", "79", "80", "100"]
        let expected = ["low", "low", "moderate", "moderate", "good", "good", "optimal", "optimal"]
        for (score, band) in zip(samples, expected) {
            harness.service.track(.readinessViewed, properties: [
                "score": score,
                "hrv": "48",
                "resting_hr": "55",
                "summary": "HRV 48 ms, resting heart rate 55"
            ])
            let props = harness.sink.events.last?.properties ?? [:]
            #expect(props == ["band": band])
            #expect(props["score"] == nil)
            #expect(!props.values.joined(separator: " ").contains(score))
            #expect(!props.values.joined(separator: " ").contains("HRV"))
            #expect(!props.values.joined(separator: " ").contains("55"))
        }

        harness.service.track(.readinessViewed, properties: ["band": "optimal"])
        #expect(harness.sink.events.last?.properties == ["band": "optimal"])

        let narrative = "Readiness 72 with HRV 41 ms for athlete ada@example.com"
        harness.service.track(.readinessViewed, properties: ["score": narrative])
        let scrubbed = harness.sink.events.last?.properties ?? [:]
        #expect(scrubbed == ["band": "unknown"])
        #expect(!scrubbed.values.joined(separator: " ").contains("72"))
        #expect(!scrubbed.values.joined(separator: " ").contains("ada@example.com"))
        #expect(!scrubbed.values.joined(separator: " ").contains("HRV"))
    }

    @Test func purchaseFailed_mapsLocalizedErrorsBeforeTheSink() {
        let harness = makeHarness()
        defer { harness.destroy() }

        let localized = "Unable to connect to the App Store for ada@example.com. Please check your internet connection and try again."
        harness.service.track(.purchaseFailed, properties: ["message": localized])
        #expect(harness.sink.events.last?.properties == ["code": PurchaseFailureCode.networkError.rawValue])
        #expect(sinkText(harness.sink).contains(localized) == false)
        #expect(sinkText(harness.sink).contains("ada@example.com") == false)

        let connectOnly = "Could not connect to the App Store."
        harness.service.track(.purchaseFailed, properties: ["message": connectOnly])
        #expect(harness.sink.events.last?.properties == ["code": "network_error"])
        #expect(!sinkText(harness.sink).contains(connectOnly))

        let storeCopy = "This product is unavailable in the App Store."
        harness.service.track(.purchaseFailed, properties: ["message": storeCopy])
        #expect(harness.sink.events.last?.properties == ["code": "store_problem"])
        #expect(!sinkText(harness.sink).contains(storeCopy))

        let cancelled = NSError(
            domain: SKErrorDomain,
            code: SKError.Code.paymentCancelled.rawValue,
            userInfo: [NSLocalizedDescriptionKey: "Payment was cancelled for Ada Lovelace."]
        )
        harness.service.track(
            .purchaseFailed,
            properties: AnalyticsPrivacy.purchaseFailureProperties(for: cancelled)
        )
        #expect(harness.sink.events.last?.properties == ["code": "user_cancelled"])

        let notAllowed = NSError(
            domain: SKErrorDomain,
            code: SKError.Code.paymentNotAllowed.rawValue,
            userInfo: [NSLocalizedDescriptionKey: "Purchases are not allowed on this device (family member)."]
        )
        harness.service.track(
            .purchaseFailed,
            properties: AnalyticsPrivacy.purchaseFailureProperties(for: notAllowed)
        )
        #expect(harness.sink.events.last?.properties == ["code": "not_allowed"])

        let offline = NSError(
            domain: NSURLErrorDomain,
            code: NSURLErrorNotConnectedToInternet,
            userInfo: [NSLocalizedDescriptionKey: "The Internet connection appears to be offline."]
        )
        harness.service.track(
            .purchaseFailed,
            properties: AnalyticsPrivacy.purchaseFailureProperties(for: offline)
        )
        #expect(harness.sink.events.last?.properties == ["code": "network_error"])

        harness.service.track(
            .purchaseFailed,
            properties: AnalyticsPrivacy.purchaseFailureProperties(for: PurchaseServiceError.notConfigured)
        )
        #expect(harness.sink.events.last?.properties == ["code": "not_configured"])

        let unavailable = NSError(
            domain: SKErrorDomain,
            code: SKError.Code.storeProductNotAvailable.rawValue,
            userInfo: [NSLocalizedDescriptionKey: "This product is not available in the App Store for this Apple ID."]
        )
        harness.service.track(
            .purchaseFailed,
            properties: AnalyticsPrivacy.purchaseFailureProperties(for: unavailable)
        )
        #expect(harness.sink.events.last?.properties == ["code": "store_problem"])

        harness.service.track(
            .purchaseFailed,
            properties: AnalyticsPrivacy.purchaseFailureProperties(
                for: PurchaseServiceError.underlying("Billing failed for user@example.com token=abc")
            )
        )
        #expect(harness.sink.events.last?.properties == ["code": "unknown"])

        harness.service.track(.purchaseFailed, properties: ["message": "entitlement_not_active"])
        #expect(harness.sink.events.last?.properties == ["code": "entitlement_not_active"])

        let leaked = sinkText(harness.sink)
        #expect(!leaked.contains("ada@example.com"))
        #expect(!leaked.contains("Ada Lovelace"))
        #expect(!leaked.contains("user@example.com"))
        #expect(!leaked.contains("family member"))
        #expect(!leaked.contains("token=abc"))
        #expect(!leaked.contains("Internet connection"))
        #expect(!leaked.contains("Apple ID"))
    }

    @Test func multiplexSink_forwardsEveryAcceptedFunnelEvent() {
        let harness = makeHarness()
        defer { harness.destroy() }
        let extra = RecordingAnalyticsSink()
        let mux = MultiplexAnalyticsSink(sinks: [harness.sink, extra])
        harness.service.sink = mux

        #expect(harness.service.trackReviewPromptShown(surface: "post_workout"))
        #expect(!harness.service.trackOnboardingCompleted(path: .skip) == false)
        #expect(harness.service.trackOnboardingCompleted(path: .skip))
        #expect(!harness.service.trackOnboardingCompleted(path: .explore))

        #expect(harness.sink.events.map(\.event) == [.reviewPromptShown, .onboardingCompleted])
        #expect(extra.events.map(\.event) == [.reviewPromptShown, .onboardingCompleted])
        #expect(harness.service.funnelSnapshot.reviewPromptShownCount == 1)
        #expect(harness.service.funnelSnapshot.onboardingCompletedCount == 1)
    }

    @Test func loggerSink_acceptsFunnelAndExistingEvents() {
        let logger = LoggerAnalyticsSink()
        logger.track(.onboardingCompleted, properties: ["path": "skip", "count": "1"])
        logger.track(.purchaseCompleted, properties: [:])
        logger.track(.paywallViewed, properties: ["feature": "aiCoach", "source": "home_card", "count": "2"])
    }

    private final class Clock {
        var date: Date
        init(_ date: Date) { self.date = date }
    }

    private struct Harness {
        var suiteName: String
        var defaults: UserDefaults
        var clock: Clock
        var sink: RecordingAnalyticsSink
        var service: AnalyticsService

        func destroy() {
            defaults.removePersistentDomain(forName: suiteName)
        }
    }

    private func makeHarness(
        now: Date = Date(timeIntervalSince1970: 1_800_000_000),
        workoutKeyLimit: Int = 64
    ) -> Harness {
        let suiteName = "fitlog.tests.funnel.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let clock = Clock(now)
        let store = FunnelAnalyticsStore(defaults: defaults, workoutKeyLimit: workoutKeyLimit)
        let sink = RecordingAnalyticsSink()
        let service = AnalyticsService(sink: sink, store: store, now: { clock.date })
        return Harness(suiteName: suiteName, defaults: defaults, clock: clock, sink: sink, service: service)
    }
}

@Suite
struct TrialStartDetectorTests {

    @Test func revenueCatTrial_ignoresPaidIntroPromoAndInactive() {
        let started = utcDate(year: 2026, month: 8, day: 2, hour: 12)
        #expect(TrialStartDetector.revenueCatObservation(
            isActive: true,
            isTrialPeriod: false,
            isPromotional: false,
            productID: RevenueCatConfig.monthlyProductID,
            startedAt: started
        ) == nil)
        #expect(TrialStartDetector.revenueCatObservation(
            isActive: false,
            isTrialPeriod: true,
            isPromotional: false,
            productID: RevenueCatConfig.monthlyProductID,
            startedAt: started
        ) == nil)
        #expect(TrialStartDetector.revenueCatObservation(
            isActive: true,
            isTrialPeriod: true,
            isPromotional: true,
            productID: RevenueCatConfig.monthlyProductID,
            startedAt: started
        ) == nil)
        #expect(TrialStartDetector.revenueCatObservation(
            isActive: true,
            isTrialPeriod: true,
            isPromotional: false,
            productID: "rc_promo_premium",
            startedAt: started
        ) == nil)

        let trial = TrialStartDetector.revenueCatObservation(
            isActive: true,
            isTrialPeriod: true,
            isPromotional: false,
            productID: RevenueCatConfig.monthlyProductID,
            startedAt: started
        )
        #expect(trial?.channel == .revenueCat)
        #expect(trial?.startedAt == started)
        #expect(trial?.dedupeKey == "trial|\(RevenueCatConfig.monthlyProductID)|2026-08-02")
    }

    @Test func dedupeKey_collapsesUnknownProductsAndUsesUTCDay() {
        let morning = utcDate(year: 2026, month: 8, day: 2, hour: 1)
        let evening = utcDate(year: 2026, month: 8, day: 2, hour: 23)
        let nextDay = utcDate(year: 2026, month: 8, day: 3, hour: 0)
        let monthlyMorning = TrialStartDetector.dedupeKey(
            productID: RevenueCatConfig.monthlyProductID,
            startedAt: morning
        )
        let monthlyEvening = TrialStartDetector.dedupeKey(
            productID: RevenueCatConfig.monthlyProductID,
            startedAt: evening
        )
        #expect(monthlyMorning == monthlyEvening)
        #expect(monthlyMorning != TrialStartDetector.dedupeKey(
            productID: RevenueCatConfig.monthlyProductID,
            startedAt: nextDay
        ))

        let leaked = TrialStartDetector.dedupeKey(productID: "user@example.com", startedAt: morning)
        #expect(leaked == "trial|subscription|2026-08-02")
        #expect(TrialStartDetector.productToken(RevenueCatConfig.lifetimeProductID) == RevenueCatConfig.lifetimeProductID)
        #expect(!AnalyticsPrivacy.containsDisallowedContent(leaked))
    }
}

@MainActor
private final class RecordingAnalyticsSink: AnalyticsSink {
    private(set) var events: [(event: AnalyticsEvent, properties: [String: String])] = []

    func track(_ event: AnalyticsEvent, properties: [String: String]) {
        events.append((event, properties))
    }

    func properties(for event: AnalyticsEvent) -> [[String: String]] {
        events.filter { $0.event == event }.map { normalized($0.properties) }
    }

    private func normalized(_ properties: [String: String]) -> [String: String] {
        properties
    }
}

private extension AnalyticsService {
    /// Extra parameter so this call is not ambiguous with the production `track` overload.
    func track(
        _ event: AnalyticsEvent,
        properties: [String: String],
        dedupeViaTrialWith unused: Void?
    ) {
        track(event, properties: properties)
    }
}

private func utcDate(year: Int, month: Int, day: Int, hour: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
}

private func jsonText(_ value: some Encodable) throws -> String {
    let data = try JSONEncoder().encode(value)
    return String(data: data, encoding: .utf8) ?? ""
}

@MainActor
private func sinkText(_ sink: RecordingAnalyticsSink) -> String {
    sink.events
        .flatMap { event in
            event.properties.map { "\($0.key)=\($0.value)" }
        }
        .joined(separator: "\n")
}

@MainActor
private func persistedText(_ defaults: UserDefaults) throws -> String {
    let data = try #require(defaults.data(forKey: FunnelAnalyticsStore.storageKey))
    return String(data: data, encoding: .utf8) ?? ""
}

private func assertSnapshotKeysAreCategorical(_ snapshot: FunnelSnapshot) throws {
    let data = try JSONEncoder().encode(snapshot)
    let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let allowed: Set<String> = [
        "onboardingCompletedCount",
        "onboardingCompletedAt",
        "onboardingPath",
        "workoutsLoggedCount",
        "firstWorkoutLoggedAt",
        "lastWorkoutLoggedAt",
        "paywallViewedCount",
        "firstPaywallViewedAt",
        "lastPaywallViewedAt",
        "lastPaywallFeature",
        "lastPaywallSource",
        "trialStartedCount",
        "trialStartedAt",
        "lastTrialStartedAt",
        "lastTrialChannel",
        "reviewPromptShownCount",
        "firstReviewPromptShownAt",
        "lastReviewPromptShownAt",
        "lastReviewSurface"
    ]
    #expect(Set(object.keys).isSubset(of: allowed))
}

//
//  AppStoreReviewPromptTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

private let reviewNow = Date(timeIntervalSince1970: 1_700_000_000)

private func eligibleContext(
    completedSessionCount: Int = 3,
    isFirstPersonalRecord: Bool = false,
    isFirstLaunch: Bool = false,
    isOnboarding: Bool = false,
    isPaywallPresented: Bool = false,
    hasFailedPurchase: Bool = false,
    lastPromptAt: Date? = nil,
    now: Date = reviewNow
) -> AppStoreReviewPromptContext {
    AppStoreReviewPromptContext(
        completedSessionCount: completedSessionCount,
        isFirstPersonalRecord: isFirstPersonalRecord,
        isFirstLaunch: isFirstLaunch,
        isOnboarding: isOnboarding,
        isPaywallPresented: isPaywallPresented,
        hasFailedPurchase: hasFailedPurchase,
        lastPromptAt: lastPromptAt,
        now: now
    )
}

@Suite
struct AppStoreReviewPromptPolicyTests {

    @Test func thirdCompletedSession_isEligible() {
        let context = eligibleContext(completedSessionCount: 3)
        #expect(AppStoreReviewPromptPolicy.isEligible(context))
        #expect(AppStoreReviewPromptPolicy.trigger(for: context) == .completedSession)
    }

    @Test func laterCompletedSession_staysEligible() {
        let context = eligibleContext(completedSessionCount: 8)
        #expect(AppStoreReviewPromptPolicy.trigger(for: context) == .completedSession)
    }

    @Test func firstPersonalRecord_isEligibleBeforeThirdSession() {
        let context = eligibleContext(completedSessionCount: 1, isFirstPersonalRecord: true)
        #expect(AppStoreReviewPromptPolicy.isEligible(context))
        #expect(AppStoreReviewPromptPolicy.trigger(for: context) == .firstPersonalRecord)
    }

    @Test func firstPersonalRecord_onThirdSession_prefersFirstPRTrigger() {
        let context = eligibleContext(completedSessionCount: 3, isFirstPersonalRecord: true)
        #expect(AppStoreReviewPromptPolicy.trigger(for: context) == .firstPersonalRecord)
    }

    @Test func fewerThanThreeSessions_withoutPR_isIneligible() {
        for count in 0..<AppStoreReviewPromptPolicy.minimumCompletedSessions {
            let context = eligibleContext(completedSessionCount: count, isFirstPersonalRecord: false)
            #expect(!AppStoreReviewPromptPolicy.isEligible(context))
            #expect(AppStoreReviewPromptPolicy.trigger(for: context) == nil)
        }
    }

    @Test func repeatPR_beforeThirdSession_isIneligible() {
        let context = eligibleContext(completedSessionCount: 2, isFirstPersonalRecord: false)
        #expect(!AppStoreReviewPromptPolicy.isEligible(context))
    }

    @Test func cooldownActive_blocksSessionMilestoneAndFirstPR() {
        let lastPrompt = reviewNow.addingTimeInterval(-AppStoreReviewPromptPolicy.cooldownInterval + 1)
        let session = eligibleContext(completedSessionCount: 6, lastPromptAt: lastPrompt)
        let firstPR = eligibleContext(completedSessionCount: 1, isFirstPersonalRecord: true, lastPromptAt: lastPrompt)
        #expect(AppStoreReviewPromptPolicy.isCooldownActive(lastPromptAt: lastPrompt, now: reviewNow))
        #expect(!AppStoreReviewPromptPolicy.isEligible(session))
        #expect(!AppStoreReviewPromptPolicy.isEligible(firstPR))
    }

    @Test func cooldownExpired_allowsAnotherPrompt() {
        let lastPrompt = reviewNow.addingTimeInterval(-AppStoreReviewPromptPolicy.cooldownInterval)
        let context = eligibleContext(completedSessionCount: 4, lastPromptAt: lastPrompt)
        #expect(!AppStoreReviewPromptPolicy.isCooldownActive(lastPromptAt: lastPrompt, now: reviewNow))
        #expect(AppStoreReviewPromptPolicy.isEligible(context))
    }

    @Test func expiredCooldown_withoutPositiveMoment_staysIneligible() {
        let lastPrompt = reviewNow.addingTimeInterval(-AppStoreReviewPromptPolicy.cooldownInterval)
        let context = eligibleContext(completedSessionCount: 2, isFirstPersonalRecord: false, lastPromptAt: lastPrompt)
        #expect(!AppStoreReviewPromptPolicy.isEligible(context))
    }

    @Test func missingCooldown_isNotActive() {
        #expect(!AppStoreReviewPromptPolicy.isCooldownActive(lastPromptAt: nil, now: reviewNow))
    }

    @Test func firstLaunch_blocksOtherwiseEligibleMoments() {
        let session = eligibleContext(completedSessionCount: 5, isFirstLaunch: true)
        let firstPR = eligibleContext(completedSessionCount: 1, isFirstPersonalRecord: true, isFirstLaunch: true)
        #expect(!AppStoreReviewPromptPolicy.isEligible(session))
        #expect(!AppStoreReviewPromptPolicy.isEligible(firstPR))
    }

    @Test func onboarding_blocksOtherwiseEligibleMoments() {
        let session = eligibleContext(completedSessionCount: 5, isOnboarding: true)
        let firstPR = eligibleContext(completedSessionCount: 2, isFirstPersonalRecord: true, isOnboarding: true)
        #expect(!AppStoreReviewPromptPolicy.isEligible(session))
        #expect(!AppStoreReviewPromptPolicy.isEligible(firstPR))
    }

    @Test func paywall_blocksOtherwiseEligibleMoments() {
        let session = eligibleContext(completedSessionCount: 5, isPaywallPresented: true)
        let firstPR = eligibleContext(completedSessionCount: 1, isFirstPersonalRecord: true, isPaywallPresented: true)
        #expect(!AppStoreReviewPromptPolicy.isEligible(session))
        #expect(!AppStoreReviewPromptPolicy.isEligible(firstPR))
    }

    @Test func failedPurchase_blocksOtherwiseEligibleMoments() {
        let session = eligibleContext(completedSessionCount: 5, hasFailedPurchase: true)
        let firstPR = eligibleContext(completedSessionCount: 1, isFirstPersonalRecord: true, hasFailedPurchase: true)
        #expect(!AppStoreReviewPromptPolicy.isEligible(session))
        #expect(!AppStoreReviewPromptPolicy.isEligible(firstPR))
    }

    @Test func blocksForPaywall_whenPaywallIsUpOrWillFollowCompletion() {
        #expect(
            AppStoreReviewPromptPolicy.blocksForPaywall(
                paywallPresented: true,
                isPremium: true,
                hasSeenPostWorkoutPaywall: true,
                completedSessionCount: 1
            )
        )
        #expect(
            AppStoreReviewPromptPolicy.blocksForPaywall(
                paywallPresented: false,
                isPremium: false,
                hasSeenPostWorkoutPaywall: false,
                completedSessionCount: 3
            )
        )
        #expect(
            !AppStoreReviewPromptPolicy.blocksForPaywall(
                paywallPresented: false,
                isPremium: false,
                hasSeenPostWorkoutPaywall: true,
                completedSessionCount: 3
            )
        )
        #expect(
            !AppStoreReviewPromptPolicy.blocksForPaywall(
                paywallPresented: false,
                isPremium: true,
                hasSeenPostWorkoutPaywall: false,
                completedSessionCount: 3
            )
        )
        #expect(
            !AppStoreReviewPromptPolicy.blocksForPaywall(
                paywallPresented: false,
                isPremium: false,
                hasSeenPostWorkoutPaywall: false,
                completedSessionCount: 2
            )
        )
    }

    @Test func writeReviewURL_matchesAppStoreListing() {
        #expect(AppStoreLinks.writeReview.absoluteString == "https://apps.apple.com/app/id6759616774?action=write-review")
        #expect(AppStoreLinks.writeReview.scheme == "https")
        #expect(AppStoreLinks.rateLinkTitle == "Rate Workout Log AI")
    }
}

@MainActor
private final class RecordingAnalyticsSink: AnalyticsSink {
    private(set) var events: [(event: AnalyticsEvent, properties: [String: String])] = []

    func track(_ event: AnalyticsEvent, properties: [String: String]) {
        events.append((event, properties))
    }
}

@MainActor
private final class StubAppStoreReviewRequester: AppStoreReviewRequesting {
    var requestCount = 0
    var result = true

    func requestReview() -> Bool {
        requestCount += 1
        return result
    }
}

@Suite
@MainActor
struct AppStoreReviewPromptCoordinatorTests {

    private func makePreferences(launches: Int) -> UserPreferences {
        let suite = UserDefaults(suiteName: "fitlog.tests.review.\(UUID().uuidString)")!
        let preferences = UserPreferences(defaults: suite)
        for _ in 0..<launches {
            preferences.recordAppLaunch()
        }
        return preferences
    }

    private func makeCoordinator(
        requester: StubAppStoreReviewRequester,
        sink: RecordingAnalyticsSink,
        now: Date = reviewNow
    ) -> AppStoreReviewPromptCoordinator {
        AppStoreReviewPromptCoordinator(
            requester: requester,
            analytics: sink,
            now: { now }
        )
    }

    @Test func thirdSession_requestsReviewPersistsCooldownAndEmitsAnalytics() {
        let requester = StubAppStoreReviewRequester()
        let sink = RecordingAnalyticsSink()
        let coordinator = makeCoordinator(requester: requester, sink: sink)
        let preferences = makePreferences(launches: 2)

        let prompted = coordinator.considerPrompt(
            personalRecordCount: 0,
            completedSessionCount: 3,
            isOnboarding: false,
            isPaywallPresented: false,
            preferences: preferences
        )

        #expect(prompted)
        #expect(requester.requestCount == 1)
        #expect(sink.events.count == 1)
        #expect(sink.events.first?.event == .reviewPromptShown)
        #expect(sink.events.first?.properties["reason"] == AppStoreReviewPromptTrigger.completedSession.rawValue)
        #expect(preferences.lastAppStoreReviewPromptAt == reviewNow)

        let repeated = coordinator.considerPrompt(
            personalRecordCount: 0,
            completedSessionCount: 4,
            isOnboarding: false,
            isPaywallPresented: false,
            preferences: preferences
        )
        #expect(!repeated)
        #expect(requester.requestCount == 1)
        #expect(sink.events.count == 1)
    }

    @Test func cooldown_roundTripsAndExpires() {
        let suiteName = "fitlog.tests.review.persist.\(UUID().uuidString)"
        let suite = UserDefaults(suiteName: suiteName)!
        let preferences = UserPreferences(defaults: suite)
        preferences.recordAppLaunch()
        preferences.recordAppLaunch()
        let storedAt = reviewNow.addingTimeInterval(-AppStoreReviewPromptPolicy.cooldownInterval)
        preferences.recordAppStoreReviewPrompt(at: storedAt)

        let reloaded = UserPreferences(defaults: suite)
        #expect(reloaded.lastAppStoreReviewPromptAt == storedAt)
        #expect(!reloaded.isFirstLaunch)

        let requester = StubAppStoreReviewRequester()
        let sink = RecordingAnalyticsSink()
        let coordinator = makeCoordinator(requester: requester, sink: sink)
        let prompted = coordinator.considerPrompt(
            personalRecordCount: 0,
            completedSessionCount: 5,
            isOnboarding: false,
            isPaywallPresented: false,
            preferences: reloaded
        )
        #expect(prompted)
        #expect(sink.events.map(\.event) == [.reviewPromptShown])
    }

    @Test func activeCooldown_doesNotRequestOrEmitAnalytics() {
        let requester = StubAppStoreReviewRequester()
        let sink = RecordingAnalyticsSink()
        let coordinator = makeCoordinator(requester: requester, sink: sink)
        let preferences = makePreferences(launches: 2)
        preferences.recordAppStoreReviewPrompt(
            at: reviewNow.addingTimeInterval(-AppStoreReviewPromptPolicy.cooldownInterval + 1)
        )

        let prompted = coordinator.considerPrompt(
            personalRecordCount: 1,
            completedSessionCount: 6,
            isOnboarding: false,
            isPaywallPresented: false,
            preferences: preferences
        )
        #expect(!prompted)
        #expect(requester.requestCount == 0)
        #expect(sink.events.isEmpty)
    }

    @Test func firstPR_requestsReviewBeforeThirdSession() {
        let requester = StubAppStoreReviewRequester()
        let sink = RecordingAnalyticsSink()
        let coordinator = makeCoordinator(requester: requester, sink: sink)
        let preferences = makePreferences(launches: 2)

        let prompted = coordinator.considerPrompt(
            personalRecordCount: 2,
            completedSessionCount: 1,
            isOnboarding: false,
            isPaywallPresented: false,
            preferences: preferences
        )
        #expect(prompted)
        #expect(preferences.hasLoggedPersonalRecord)
        #expect(sink.events.first?.properties["reason"] == AppStoreReviewPromptTrigger.firstPersonalRecord.rawValue)
    }

    @Test func fewerThanThreeSessions_withoutPR_doesNotEmitAnalytics() {
        let requester = StubAppStoreReviewRequester()
        let sink = RecordingAnalyticsSink()
        let coordinator = makeCoordinator(requester: requester, sink: sink)
        let preferences = makePreferences(launches: 2)

        let prompted = coordinator.considerPrompt(
            personalRecordCount: 0,
            completedSessionCount: 2,
            isOnboarding: false,
            isPaywallPresented: false,
            preferences: preferences
        )
        #expect(!prompted)
        #expect(requester.requestCount == 0)
        #expect(sink.events.isEmpty)
        #expect(preferences.lastAppStoreReviewPromptAt == nil)
    }

    @Test func firstLaunch_consumesFirstPRWithoutPrompting() {
        let requester = StubAppStoreReviewRequester()
        let sink = RecordingAnalyticsSink()
        let coordinator = makeCoordinator(requester: requester, sink: sink)
        let preferences = makePreferences(launches: 1)
        #expect(preferences.isFirstLaunch)

        let blocked = coordinator.considerPrompt(
            personalRecordCount: 1,
            completedSessionCount: 1,
            isOnboarding: false,
            isPaywallPresented: false,
            preferences: preferences
        )
        #expect(!blocked)
        #expect(preferences.hasLoggedPersonalRecord)
        #expect(sink.events.isEmpty)

        preferences.recordAppLaunch()
        let stillNotFirstPR = coordinator.considerPrompt(
            personalRecordCount: 1,
            completedSessionCount: 2,
            isOnboarding: false,
            isPaywallPresented: false,
            preferences: preferences
        )
        #expect(!stillNotFirstPR)
        #expect(requester.requestCount == 0)
    }

    @Test func onboarding_doesNotRequestOrEmitAnalytics() {
        let requester = StubAppStoreReviewRequester()
        let sink = RecordingAnalyticsSink()
        let coordinator = makeCoordinator(requester: requester, sink: sink)
        let preferences = makePreferences(launches: 2)

        let prompted = coordinator.considerPrompt(
            personalRecordCount: 0,
            completedSessionCount: 4,
            isOnboarding: true,
            isPaywallPresented: false,
            preferences: preferences
        )
        #expect(!prompted)
        #expect(sink.events.isEmpty)
        #expect(preferences.lastAppStoreReviewPromptAt == nil)
    }

    @Test func paywall_doesNotRequestOrEmitAnalytics() {
        let requester = StubAppStoreReviewRequester()
        let sink = RecordingAnalyticsSink()
        let coordinator = makeCoordinator(requester: requester, sink: sink)
        let preferences = makePreferences(launches: 2)

        let prompted = coordinator.considerPrompt(
            personalRecordCount: 0,
            completedSessionCount: 4,
            isOnboarding: false,
            isPaywallPresented: true,
            preferences: preferences
        )
        #expect(!prompted)
        #expect(requester.requestCount == 0)
        #expect(sink.events.isEmpty)
    }

    @Test func failedPurchase_blocksUntilCleared() {
        let suiteName = "fitlog.tests.review.purchase.\(UUID().uuidString)"
        let suite = UserDefaults(suiteName: suiteName)!
        let preferences = UserPreferences(defaults: suite)
        preferences.recordAppLaunch()
        preferences.recordAppLaunch()
        preferences.recordPurchaseFailure()

        let reloaded = UserPreferences(defaults: suite)
        #expect(reloaded.hasUnresolvedPurchaseFailure)

        let requester = StubAppStoreReviewRequester()
        let sink = RecordingAnalyticsSink()
        let coordinator = makeCoordinator(requester: requester, sink: sink)
        let blocked = coordinator.considerPrompt(
            personalRecordCount: 1,
            completedSessionCount: 4,
            isOnboarding: false,
            isPaywallPresented: false,
            preferences: reloaded
        )
        #expect(!blocked)
        #expect(sink.events.isEmpty)

        reloaded.clearPurchaseFailure()
        let prompted = coordinator.considerPrompt(
            personalRecordCount: 0,
            completedSessionCount: 4,
            isOnboarding: false,
            isPaywallPresented: false,
            preferences: reloaded
        )
        #expect(prompted)
        #expect(sink.events.map(\.event) == [.reviewPromptShown])
        #expect(!reloaded.hasUnresolvedPurchaseFailure)
    }

    @Test func unavailableScene_doesNotPersistCooldownOrAnalytics() {
        let requester = StubAppStoreReviewRequester()
        requester.result = false
        let sink = RecordingAnalyticsSink()
        let coordinator = makeCoordinator(requester: requester, sink: sink)
        let preferences = makePreferences(launches: 2)

        let prompted = coordinator.considerPrompt(
            personalRecordCount: 0,
            completedSessionCount: 3,
            isOnboarding: false,
            isPaywallPresented: false,
            preferences: preferences
        )
        #expect(!prompted)
        #expect(requester.requestCount == 1)
        #expect(preferences.lastAppStoreReviewPromptAt == nil)
        #expect(sink.events.isEmpty)

        requester.result = true
        let retried = coordinator.considerPrompt(
            personalRecordCount: 0,
            completedSessionCount: 3,
            isOnboarding: false,
            isPaywallPresented: false,
            preferences: preferences
        )
        #expect(retried)
        #expect(sink.events.count == 1)
    }

    @Test func shareSheet_defersPromptUntilDismissAndPreservesFirstPR() {
        let requester = StubAppStoreReviewRequester()
        let sink = RecordingAnalyticsSink()
        let coordinator = makeCoordinator(requester: requester, sink: sink)
        let preferences = makePreferences(launches: 2)

        #expect(coordinator.setSharePresentationActive(true) == false)
        let held = coordinator.considerPrompt(
            personalRecordCount: 1,
            completedSessionCount: 1,
            isOnboarding: false,
            isPaywallPresented: false,
            preferences: preferences
        )
        #expect(!held)
        #expect(requester.requestCount == 0)
        #expect(!preferences.hasLoggedPersonalRecord)
        #expect(preferences.lastAppStoreReviewPromptAt == nil)

        let flushed = coordinator.setSharePresentationActive(false)
        #expect(flushed)
        #expect(requester.requestCount == 1)
        #expect(preferences.hasLoggedPersonalRecord)
        #expect(sink.events.first?.properties["reason"] == AppStoreReviewPromptTrigger.firstPersonalRecord.rawValue)

        let later = coordinator.considerPrompt(
            personalRecordCount: 0,
            completedSessionCount: 3,
            isOnboarding: false,
            isPaywallPresented: false,
            preferences: preferences
        )
        #expect(!later)
        #expect(requester.requestCount == 1)
    }

    @Test func shareSheet_ineligiblePromptStaysQuietAfterDismiss() {
        let requester = StubAppStoreReviewRequester()
        let sink = RecordingAnalyticsSink()
        let coordinator = makeCoordinator(requester: requester, sink: sink)
        let preferences = makePreferences(launches: 2)

        coordinator.setSharePresentationActive(true)
        let held = coordinator.considerPrompt(
            personalRecordCount: 0,
            completedSessionCount: 2,
            isOnboarding: false,
            isPaywallPresented: false,
            preferences: preferences
        )
        #expect(!held)
        let flushed = coordinator.setSharePresentationActive(false)
        #expect(flushed)
        #expect(requester.requestCount == 0)
        #expect(sink.events.isEmpty)
        #expect(preferences.lastAppStoreReviewPromptAt == nil)
    }

    @Test func cancelShareHold_dropsQueuedPrompt() {
        let requester = StubAppStoreReviewRequester()
        let sink = RecordingAnalyticsSink()
        let coordinator = makeCoordinator(requester: requester, sink: sink)
        let preferences = makePreferences(launches: 2)

        coordinator.setSharePresentationActive(true)
        _ = coordinator.considerPrompt(
            personalRecordCount: 0,
            completedSessionCount: 4,
            isOnboarding: false,
            isPaywallPresented: false,
            preferences: preferences
        )
        coordinator.cancelShareHold()
        #expect(requester.requestCount == 0)

        let prompted = coordinator.considerPrompt(
            personalRecordCount: 0,
            completedSessionCount: 4,
            isOnboarding: false,
            isPaywallPresented: false,
            preferences: preferences
        )
        #expect(prompted)
        #expect(requester.requestCount == 1)
    }
}

struct CompletionShareReviewGateTests {

    @Test func settledRequestsOnce() {
        var gate = CompletionShareReviewGate()
        #expect(gate.completionSettled() == .request)
        #expect(gate.completionSettled() == .none)
        #expect(gate.completionDismissed() == .none)
        #expect(gate.shareDismissed() == .none)
    }

    @Test func openShareHoldsUntilDismiss() {
        var gate = CompletionShareReviewGate()
        gate.shareBecameVisible()
        #expect(gate.completionSettled() == .none)
        #expect(gate.completionDismissed() == .none)
        #expect(gate.shareDismissed() == .request)
        #expect(gate.shareDismissed() == .none)
    }

    @Test func shareDismissAfterSettleDoesNotRequestAgain() {
        var gate = CompletionShareReviewGate()
        #expect(gate.completionSettled() == .request)
        gate.shareBecameVisible()
        #expect(gate.shareDismissed() == .none)
    }

    @Test func markRequestedSkipsLaterDismiss() {
        var gate = CompletionShareReviewGate()
        gate.shareBecameVisible()
        gate.markRequested()
        #expect(gate.shareDismissed() == .none)
        #expect(gate.completionDismissed() == .none)
    }
}

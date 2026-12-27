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
    personalRecordCount: Int = 0,
    isFirstLaunch: Bool = false,
    isOnboarding: Bool = false,
    isPaywallPresented: Bool = false,
    hasFailedPurchase: Bool = false,
    isWorkoutInProgress: Bool = false,
    lastPromptAt: Date? = nil,
    lastUserVisibleErrorAt: Date? = nil,
    lastPaywallDismissedAt: Date? = nil,
    lastCrashDetectedAt: Date? = nil,
    promptHistory: [Date] = [],
    now: Date = reviewNow
) -> AppStoreReviewPromptContext {
    AppStoreReviewPromptContext(
        completedSessionCount: completedSessionCount,
        personalRecordCount: personalRecordCount,
        isFirstLaunch: isFirstLaunch,
        isOnboarding: isOnboarding,
        isPaywallPresented: isPaywallPresented,
        hasFailedPurchase: hasFailedPurchase,
        isWorkoutInProgress: isWorkoutInProgress,
        lastPromptAt: lastPromptAt,
        lastUserVisibleErrorAt: lastUserVisibleErrorAt,
        lastPaywallDismissedAt: lastPaywallDismissedAt,
        lastCrashDetectedAt: lastCrashDetectedAt,
        promptHistory: promptHistory,
        now: now
    )
}

private let hour: TimeInterval = 60 * 60
private let day: TimeInterval = 24 * hour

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

    @Test func personalRecord_isEligibleBeforeThirdSession() {
        let context = eligibleContext(completedSessionCount: 1, personalRecordCount: 1)
        #expect(AppStoreReviewPromptPolicy.isEligible(context))
        #expect(AppStoreReviewPromptPolicy.trigger(for: context) == .personalRecord)
    }

    @Test func secondPersonalRecord_isEligibleWhenNothingBlocks() {
        let context = eligibleContext(completedSessionCount: 2, personalRecordCount: 1)
        #expect(AppStoreReviewPromptPolicy.isEligible(context))
        #expect(AppStoreReviewPromptPolicy.trigger(for: context) == .personalRecord)
        #expect(AppStoreReviewPromptPolicy.suppressionReason(for: context) == nil)
    }

    @Test func personalRecord_onThirdSession_prefersPRTrigger() {
        let context = eligibleContext(completedSessionCount: 3, personalRecordCount: 1)
        #expect(AppStoreReviewPromptPolicy.trigger(for: context) == .personalRecord)
    }

    @Test func fewerThanThreeSessions_withoutPR_isIneligible() {
        for count in 0..<AppStoreReviewPromptPolicy.minimumCompletedSessions {
            let context = eligibleContext(completedSessionCount: count, personalRecordCount: 0)
            #expect(!AppStoreReviewPromptPolicy.isEligible(context))
            #expect(AppStoreReviewPromptPolicy.trigger(for: context) == nil)
        }
    }

    @Test func zeroPersonalRecords_withFewerThanThreeSessions_isIneligible() {
        let context = eligibleContext(completedSessionCount: 2, personalRecordCount: 0)
        #expect(!AppStoreReviewPromptPolicy.isEligible(context))
    }

    @Test func cooldownActive_blocksSessionMilestoneAndFirstPR() {
        let lastPrompt = reviewNow.addingTimeInterval(-AppStoreReviewPromptPolicy.cooldownInterval + 1)
        let session = eligibleContext(completedSessionCount: 6, lastPromptAt: lastPrompt)
        let firstPR = eligibleContext(completedSessionCount: 1, personalRecordCount: 1, lastPromptAt: lastPrompt)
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
        let context = eligibleContext(completedSessionCount: 2, personalRecordCount: 0, lastPromptAt: lastPrompt)
        #expect(!AppStoreReviewPromptPolicy.isEligible(context))
    }

    @Test func missingCooldown_isNotActive() {
        #expect(!AppStoreReviewPromptPolicy.isCooldownActive(lastPromptAt: nil, now: reviewNow))
    }

    @Test func firstLaunch_blocksOtherwiseEligibleMoments() {
        let session = eligibleContext(completedSessionCount: 5, isFirstLaunch: true)
        let firstPR = eligibleContext(completedSessionCount: 1, personalRecordCount: 1, isFirstLaunch: true)
        #expect(!AppStoreReviewPromptPolicy.isEligible(session))
        #expect(!AppStoreReviewPromptPolicy.isEligible(firstPR))
    }

    @Test func onboarding_blocksOtherwiseEligibleMoments() {
        let session = eligibleContext(completedSessionCount: 5, isOnboarding: true)
        let firstPR = eligibleContext(completedSessionCount: 2, personalRecordCount: 1, isOnboarding: true)
        #expect(!AppStoreReviewPromptPolicy.isEligible(session))
        #expect(!AppStoreReviewPromptPolicy.isEligible(firstPR))
    }

    @Test func paywall_blocksOtherwiseEligibleMoments() {
        let session = eligibleContext(completedSessionCount: 5, isPaywallPresented: true)
        let firstPR = eligibleContext(completedSessionCount: 1, personalRecordCount: 1, isPaywallPresented: true)
        #expect(!AppStoreReviewPromptPolicy.isEligible(session))
        #expect(!AppStoreReviewPromptPolicy.isEligible(firstPR))
    }

    @Test func failedPurchase_blocksOtherwiseEligibleMoments() {
        let session = eligibleContext(completedSessionCount: 5, hasFailedPurchase: true)
        let firstPR = eligibleContext(completedSessionCount: 1, personalRecordCount: 1, hasFailedPurchase: true)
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
                completedSessionCount: 0
            )
        )
    }

    @Test func writeReviewURL_matchesAppStoreListing() {
        #expect(AppStoreLinks.writeReview.absoluteString == "https://apps.apple.com/app/id6759616774?action=write-review")
        #expect(AppStoreLinks.writeReview.scheme == "https")
        #expect(AppStoreLinks.rateLinkTitle == "Rate Carbide")
    }

    @Test func cooldownBoundary_119DaysBlocked_120DaysAllowed() {
        let blockedAt = reviewNow.addingTimeInterval(-(119 * day))
        let allowedAt = reviewNow.addingTimeInterval(-(120 * day))
        let blocked = eligibleContext(completedSessionCount: 4, lastPromptAt: blockedAt, promptHistory: [blockedAt])
        let allowed = eligibleContext(completedSessionCount: 4, lastPromptAt: allowedAt, promptHistory: [allowedAt])
        #expect(AppStoreReviewPromptPolicy.suppressionReason(for: blocked) == .cooldown)
        #expect(!AppStoreReviewPromptPolicy.isEligible(blocked))
        #expect(AppStoreReviewPromptPolicy.suppressionReason(for: allowed) == nil)
        #expect(AppStoreReviewPromptPolicy.isEligible(allowed))
    }

    @Test func activeWorkout_blocksOtherwiseEligibleMoments() {
        let session = eligibleContext(completedSessionCount: 5, isWorkoutInProgress: true)
        let pr = eligibleContext(completedSessionCount: 1, personalRecordCount: 1, isWorkoutInProgress: true)
        #expect(AppStoreReviewPromptPolicy.suppressionReason(for: session) == .workoutInProgress)
        #expect(!AppStoreReviewPromptPolicy.isEligible(session))
        #expect(!AppStoreReviewPromptPolicy.isEligible(pr))
    }

    @Test func recentError_23HoursBlocked_25HoursAllowed() {
        let blocked = eligibleContext(
            completedSessionCount: 4,
            lastUserVisibleErrorAt: reviewNow.addingTimeInterval(-(23 * hour))
        )
        let allowed = eligibleContext(
            completedSessionCount: 4,
            lastUserVisibleErrorAt: reviewNow.addingTimeInterval(-(25 * hour))
        )
        #expect(AppStoreReviewPromptPolicy.suppressionReason(for: blocked) == .recentError)
        #expect(!AppStoreReviewPromptPolicy.isEligible(blocked))
        #expect(AppStoreReviewPromptPolicy.suppressionReason(for: allowed) == nil)
        #expect(AppStoreReviewPromptPolicy.isEligible(allowed))
    }

    @Test func recentPaywallDismissal_23HoursBlocked_25HoursAllowed() {
        let blocked = eligibleContext(
            completedSessionCount: 4,
            lastPaywallDismissedAt: reviewNow.addingTimeInterval(-(23 * hour))
        )
        let allowed = eligibleContext(
            completedSessionCount: 4,
            lastPaywallDismissedAt: reviewNow.addingTimeInterval(-(25 * hour))
        )
        #expect(AppStoreReviewPromptPolicy.suppressionReason(for: blocked) == .recentPaywallDismissal)
        #expect(!AppStoreReviewPromptPolicy.isEligible(blocked))
        #expect(AppStoreReviewPromptPolicy.suppressionReason(for: allowed) == nil)
        #expect(AppStoreReviewPromptPolicy.isEligible(allowed))
    }

    @Test func recentCrash_6DaysBlocked_8DaysAllowed() {
        let blocked = eligibleContext(
            completedSessionCount: 4,
            lastCrashDetectedAt: reviewNow.addingTimeInterval(-(6 * day))
        )
        let allowed = eligibleContext(
            completedSessionCount: 4,
            lastCrashDetectedAt: reviewNow.addingTimeInterval(-(8 * day))
        )
        #expect(AppStoreReviewPromptPolicy.suppressionReason(for: blocked) == .recentCrash)
        #expect(!AppStoreReviewPromptPolicy.isEligible(blocked))
        #expect(AppStoreReviewPromptPolicy.suppressionReason(for: allowed) == nil)
        #expect(AppStoreReviewPromptPolicy.isEligible(allowed))
    }

    @Test func rollingCap_threePromptsIn365Days_blocksFourthEvenAfterCooldown() {
        let history = [
            reviewNow.addingTimeInterval(-(360 * day)),
            reviewNow.addingTimeInterval(-(240 * day)),
            reviewNow.addingTimeInterval(-(120 * day))
        ]
        let context = eligibleContext(
            completedSessionCount: 6,
            lastPromptAt: history.last,
            promptHistory: history
        )
        #expect(AppStoreReviewPromptPolicy.suppressionReason(for: context) == .rollingCap)
        #expect(!AppStoreReviewPromptPolicy.isEligible(context))
    }

    @Test func rollingCap_promptOlderThan365Days_isPrunedAndFreesSlot() {
        let history = [
            reviewNow.addingTimeInterval(-(400 * day)),
            reviewNow.addingTimeInterval(-(240 * day)),
            reviewNow.addingTimeInterval(-(120 * day))
        ]
        let pruned = AppStoreReviewPromptPolicy.prunedPromptHistory(history, now: reviewNow)
        #expect(pruned.count == 2)
        let context = eligibleContext(
            completedSessionCount: 6,
            lastPromptAt: history.last,
            promptHistory: history
        )
        #expect(AppStoreReviewPromptPolicy.suppressionReason(for: context) == nil)
        #expect(AppStoreReviewPromptPolicy.isEligible(context))
    }

    @Test func emptyHistory_seedsFromLegacyLastPromptAt() {
        let lastPrompt = reviewNow.addingTimeInterval(-(30 * day))
        let history = AppStoreReviewPromptPolicy.effectivePromptHistory(
            history: [],
            lastPromptAt: lastPrompt,
            now: reviewNow
        )
        #expect(history == [lastPrompt])
        let context = eligibleContext(completedSessionCount: 4, lastPromptAt: lastPrompt, promptHistory: [])
        #expect(AppStoreReviewPromptPolicy.suppressionReason(for: context) == .cooldown)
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
        #expect(sink.events.first?.properties["reason"] == AppStoreReviewPromptTrigger.personalRecord.rawValue)
    }

    @Test func secondPR_requestsReviewAfterFirstWasAlreadyLogged() {
        let requester = StubAppStoreReviewRequester()
        let sink = RecordingAnalyticsSink()
        let coordinator = makeCoordinator(requester: requester, sink: sink)
        let preferences = makePreferences(launches: 2)
        _ = preferences.registerFirstPersonalRecordIfNeeded(personalRecordCount: 1)
        #expect(preferences.hasLoggedPersonalRecord)

        let prompted = coordinator.considerPrompt(
            personalRecordCount: 1,
            completedSessionCount: 2,
            isOnboarding: false,
            isPaywallPresented: false,
            preferences: preferences
        )
        #expect(prompted)
        #expect(sink.events.first?.properties["reason"] == AppStoreReviewPromptTrigger.personalRecord.rawValue)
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
        let laterPR = coordinator.considerPrompt(
            personalRecordCount: 1,
            completedSessionCount: 2,
            isOnboarding: false,
            isPaywallPresented: false,
            preferences: preferences
        )
        #expect(laterPR)
        #expect(requester.requestCount == 1)
        #expect(sink.events.first?.properties["reason"] == AppStoreReviewPromptTrigger.personalRecord.rawValue)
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

    @Test func paywallCollision_doesNotRecordCooldownSoLaterCompletionCanPrompt() {
        let requester = StubAppStoreReviewRequester()
        let sink = RecordingAnalyticsSink()
        let coordinator = makeCoordinator(requester: requester, sink: sink)
        let preferences = makePreferences(launches: 2)

        let blocked = coordinator.considerPrompt(
            personalRecordCount: 0,
            completedSessionCount: 3,
            isOnboarding: false,
            isPaywallPresented: true,
            preferences: preferences
        )
        #expect(!blocked)
        #expect(requester.requestCount == 0)
        #expect(preferences.lastAppStoreReviewPromptAt == nil)

        let later = coordinator.considerPrompt(
            personalRecordCount: 0,
            completedSessionCount: 4,
            isOnboarding: false,
            isPaywallPresented: false,
            preferences: preferences
        )
        #expect(later)
        #expect(requester.requestCount == 1)
        #expect(sink.events.first?.properties["reason"] == AppStoreReviewPromptTrigger.completedSession.rawValue)
    }

    @Test func workoutThree_requestsReviewWhenPostWorkoutPaywallAlreadySeen() {
        let requester = StubAppStoreReviewRequester()
        let sink = RecordingAnalyticsSink()
        let coordinator = makeCoordinator(requester: requester, sink: sink)
        let preferences = makePreferences(launches: 2)

        #expect(
            !AppStoreReviewPromptPolicy.blocksForPaywall(
                paywallPresented: false,
                isPremium: false,
                hasSeenPostWorkoutPaywall: true,
                completedSessionCount: 3
            )
        )
        let prompted = coordinator.considerPrompt(
            personalRecordCount: 0,
            completedSessionCount: 3,
            isOnboarding: false,
            isPaywallPresented: false,
            preferences: preferences
        )
        #expect(prompted)
        #expect(requester.requestCount == 1)
    }

    @Test func failedPurchase_blocksUntilCleared() {
        let suiteName = "fitlog.tests.review.purchase.\(UUID().uuidString)"
        let suite = UserDefaults(suiteName: suiteName)!
        let preferences = UserPreferences(defaults: suite)
        preferences.recordAppLaunch()
        preferences.recordAppLaunch()
        preferences.recordPurchaseFailure(at: reviewNow)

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
        let stillBlockedByRecentError = coordinator.considerPrompt(
            personalRecordCount: 0,
            completedSessionCount: 4,
            isOnboarding: false,
            isPaywallPresented: false,
            preferences: reloaded
        )
        #expect(!stillBlockedByRecentError)
        #expect(!reloaded.hasUnresolvedPurchaseFailure)

        let later = makeCoordinator(
            requester: requester,
            sink: sink,
            now: reviewNow.addingTimeInterval(25 * hour)
        )
        let prompted = later.considerPrompt(
            personalRecordCount: 0,
            completedSessionCount: 4,
            isOnboarding: false,
            isPaywallPresented: false,
            preferences: reloaded
        )
        #expect(prompted)
        #expect(sink.events.map(\.event) == [.reviewPromptShown])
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
        #expect(preferences.appStoreReviewPromptHistory(now: reviewNow).isEmpty)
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
        #expect(sink.events.first?.properties["reason"] == AppStoreReviewPromptTrigger.personalRecord.rawValue)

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

    @Test func activeWorkout_doesNotRequestOrEmitAnalytics() {
        let requester = StubAppStoreReviewRequester()
        let sink = RecordingAnalyticsSink()
        let coordinator = makeCoordinator(requester: requester, sink: sink)
        let preferences = makePreferences(launches: 2)

        let prompted = coordinator.considerPrompt(
            personalRecordCount: 1,
            completedSessionCount: 4,
            isOnboarding: false,
            isPaywallPresented: false,
            isWorkoutInProgress: true,
            preferences: preferences
        )
        #expect(!prompted)
        #expect(requester.requestCount == 0)
        #expect(sink.events.isEmpty)
    }

    @Test func seedingHistory_fromLegacyLastPrompt_blocksDuringCooldown() {
        let suite = UserDefaults(suiteName: "fitlog.tests.review.seed.\(UUID().uuidString)")!
        let preferences = UserPreferences(defaults: suite)
        preferences.recordAppLaunch()
        preferences.recordAppLaunch()
        let storedAt = reviewNow.addingTimeInterval(-(30 * day))
        suite.set(storedAt.timeIntervalSince1970, forKey: "fitlog.lastAppStoreReviewPromptAt")
        let reloaded = UserPreferences(defaults: suite)
        #expect(reloaded.appStoreReviewPromptHistory(now: reviewNow) == [storedAt])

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
        #expect(!prompted)
        #expect(sink.events.isEmpty)
    }

    @Test func crashDetection_recordsWhenPreviousLaunchHasNoCleanExit() {
        let suite = UserDefaults(suiteName: "fitlog.tests.review.crash.\(UUID().uuidString)")!
        let preferences = UserPreferences(defaults: suite)
        let firstLaunch = reviewNow.addingTimeInterval(-(2 * day))
        preferences.recordLaunchStarted(at: firstLaunch)
        #expect(preferences.lastCrashDetectedAt == nil)

        let secondLaunch = reviewNow
        preferences.recordLaunchStarted(at: secondLaunch)
        #expect(preferences.lastCrashDetectedAt == secondLaunch)

        preferences.recordCleanLaunchExit(at: secondLaunch.addingTimeInterval(60))
        let thirdLaunch = secondLaunch.addingTimeInterval(day)
        preferences.recordLaunchStarted(at: thirdLaunch)
        #expect(preferences.lastCrashDetectedAt == secondLaunch)
    }

    @Test func foregroundResume_afterCleanBackground_detectsLaterCrash() {
        let suite = UserDefaults(suiteName: "fitlog.tests.review.resume.\(UUID().uuidString)")!
        let preferences = UserPreferences(defaults: suite)
        let launch = reviewNow
        preferences.recordLaunchStarted(at: launch)
        preferences.recordCleanLaunchExit(at: launch.addingTimeInterval(30))

        let resume = launch.addingTimeInterval(60)
        preferences.recordForegroundResume(at: resume)
        #expect(preferences.lastCrashDetectedAt == nil)

        let nextLaunch = resume.addingTimeInterval(120)
        preferences.recordLaunchStarted(at: nextLaunch)
        #expect(preferences.lastCrashDetectedAt == nextLaunch)
    }

    @Test func coldLaunchResume_beforeLaunchRecorded_doesNotInventCrash() {
        let suite = UserDefaults(suiteName: "fitlog.tests.review.cold-resume.\(UUID().uuidString)")!
        let previous = UserPreferences(defaults: suite)
        previous.recordLaunchStarted(at: reviewNow)
        previous.recordCleanLaunchExit(at: reviewNow.addingTimeInterval(30))

        let coldStart = UserPreferences(defaults: suite)
        coldStart.recordForegroundResume(at: reviewNow.addingTimeInterval(60))
        coldStart.recordLaunchStarted(at: reviewNow.addingTimeInterval(61))
        #expect(coldStart.lastCrashDetectedAt == nil)
    }
}

@Suite
struct ReviewPromptSuppressionRecorderTests {

    @Test func filePickerCancellation_doesNotRecordLastUserVisibleErrorAt() {
        let suite = UserDefaults(suiteName: "fitlog.tests.review.cancel.\(UUID().uuidString)")!
        let recordedAt = reviewNow

        ReviewPromptSuppressionRecorder.recordUserVisibleErrorIfNeeded(
            CancellationError(),
            at: recordedAt,
            defaults: suite
        )
        #expect(
            ReviewPromptSuppressionRecorder.date(
                forKey: ReviewPromptSuppressionRecorder.lastUserVisibleErrorAtKey,
                defaults: suite
            ) == nil
        )

        ReviewPromptSuppressionRecorder.recordUserVisibleErrorIfNeeded(
            CocoaError(.userCancelled),
            at: recordedAt,
            defaults: suite
        )
        #expect(
            ReviewPromptSuppressionRecorder.date(
                forKey: ReviewPromptSuppressionRecorder.lastUserVisibleErrorAtKey,
                defaults: suite
            ) == nil
        )

        ReviewPromptSuppressionRecorder.recordUserVisibleErrorIfNeeded(
            NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError),
            at: recordedAt,
            defaults: suite
        )
        #expect(
            ReviewPromptSuppressionRecorder.date(
                forKey: ReviewPromptSuppressionRecorder.lastUserVisibleErrorAtKey,
                defaults: suite
            ) == nil
        )
    }

    @Test func realFilePickerError_recordsLastUserVisibleErrorAt() {
        let suite = UserDefaults(suiteName: "fitlog.tests.review.real-error.\(UUID().uuidString)")!
        let recordedAt = reviewNow

        ReviewPromptSuppressionRecorder.recordUserVisibleErrorIfNeeded(
            NSError(domain: "FitLogTests.FilePicker", code: 42),
            at: recordedAt,
            defaults: suite
        )
        #expect(
            ReviewPromptSuppressionRecorder.date(
                forKey: ReviewPromptSuppressionRecorder.lastUserVisibleErrorAtKey,
                defaults: suite
            ) == recordedAt
        )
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

    @Test func paywallCollisionDoesNotBurnLaterDismiss() {
        var gate = CompletionShareReviewGate()
        #expect(gate.completionSettled() == .request)
        gate.releaseUnfulfilledRequest()
        #expect(gate.completionDismissed() == .request)
    }
}

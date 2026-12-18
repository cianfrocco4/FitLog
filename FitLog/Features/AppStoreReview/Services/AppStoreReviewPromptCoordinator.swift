//
//  AppStoreReviewPromptCoordinator.swift
//  FitLog
//
//  Applies review-prompt eligibility, asks StoreKit, then records the cooldown and analytics.
//  UI-test suppression stays at the call site: FitLogUITestLaunch.isActive is true for every XCTest run.
//

import Foundation

@MainActor
protocol AppStoreReviewRequesting: AnyObject {
    /// Asks the system to present the in-app review prompt.
    /// Returns false when no window scene is available to host it.
    func requestReview() -> Bool
}

@MainActor
final class AppStoreReviewPromptCoordinator {
    private let requester: any AppStoreReviewRequesting
    private let analytics: any AnalyticsSink
    private let now: @Sendable () -> Date

    init(
        requester: any AppStoreReviewRequesting,
        analytics: any AnalyticsSink,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.requester = requester
        self.analytics = analytics
        self.now = now
    }

    /// Considers the post-workout completion sheet. Returns true when a review prompt was requested.
    @discardableResult
    func considerPrompt(
        personalRecordCount: Int,
        completedSessionCount: Int,
        isOnboarding: Bool,
        isPaywallPresented: Bool,
        preferences: UserPreferences
    ) -> Bool {
        let isFirstPersonalRecord = preferences.registerFirstPersonalRecordIfNeeded(
            personalRecordCount: personalRecordCount
        )
        let moment = now()
        let context = AppStoreReviewPromptContext(
            completedSessionCount: completedSessionCount,
            isFirstPersonalRecord: isFirstPersonalRecord,
            isFirstLaunch: preferences.isFirstLaunch,
            isOnboarding: isOnboarding,
            isPaywallPresented: isPaywallPresented,
            hasFailedPurchase: preferences.hasUnresolvedPurchaseFailure,
            lastPromptAt: preferences.lastAppStoreReviewPromptAt,
            now: moment
        )
        guard let trigger = AppStoreReviewPromptPolicy.trigger(for: context) else { return false }
        guard requester.requestReview() else { return false }
        preferences.recordAppStoreReviewPrompt(at: moment)
        analytics.track(.reviewPromptShown, properties: ["reason": trigger.rawValue])
        return true
    }
}

@MainActor
enum AppStoreReviewPrompting {
    static let live = AppStoreReviewPromptCoordinator(
        requester: StoreKitAppStoreReviewRequester(),
        analytics: AnalyticsService.shared
    )
}

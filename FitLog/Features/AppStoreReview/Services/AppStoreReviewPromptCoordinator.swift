//
//  AppStoreReviewPromptCoordinator.swift
//  FitLog
//
//  Applies review-prompt eligibility, asks StoreKit, then records the cooldown and analytics.
//  UI-test suppression stays at the call site: FitLogUITestLaunch.isActive is true for every XCTest run.
//  `-fitlog-ui-surface-review` is the exception: it uses UITestSurfaceReviewRequester and posts a marker.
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
    private struct PendingPrompt {
        let personalRecordCount: Int
        let completedSessionCount: Int
        let isOnboarding: Bool
        let isPaywallPresented: Bool
        let isWorkoutInProgress: Bool
        let preferences: UserPreferences
    }

    private let requester: any AppStoreReviewRequesting
    private let analytics: any AnalyticsSink
    private let now: @Sendable () -> Date
    private var sharePresentationActive = false
    private var pendingPrompt: PendingPrompt?

    init(
        requester: any AppStoreReviewRequesting,
        analytics: any AnalyticsSink,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.requester = requester
        self.analytics = analytics
        self.now = now
    }

    /// Holds completion review requests while the share preview or system share sheet is up.
    /// Returns true when a prompt that was waiting is delivered as the share UI closes.
    @discardableResult
    func setSharePresentationActive(_ active: Bool) -> Bool {
        sharePresentationActive = active
        guard !active else { return false }
        return flushPendingPrompt()
    }

    /// Clears a share hold without asking StoreKit. Used when the completion sheet
    /// goes away before the preview's dismiss handler can run.
    func cancelShareHold() {
        sharePresentationActive = false
        pendingPrompt = nil
    }

    /// Considers the post-workout completion sheet. Returns true when a review prompt was requested.
    /// While a share sheet is up, the request is stored and runs from `setSharePresentationActive(false)`.
    @discardableResult
    func considerPrompt(
        personalRecordCount: Int,
        completedSessionCount: Int,
        isOnboarding: Bool,
        isPaywallPresented: Bool,
        isWorkoutInProgress: Bool = false,
        preferences: UserPreferences
    ) -> Bool {
        if sharePresentationActive {
            pendingPrompt = PendingPrompt(
                personalRecordCount: personalRecordCount,
                completedSessionCount: completedSessionCount,
                isOnboarding: isOnboarding,
                isPaywallPresented: isPaywallPresented,
                isWorkoutInProgress: isWorkoutInProgress,
                preferences: preferences
            )
            return false
        }
        pendingPrompt = nil
        return performConsiderPrompt(
            personalRecordCount: personalRecordCount,
            completedSessionCount: completedSessionCount,
            isOnboarding: isOnboarding,
            isPaywallPresented: isPaywallPresented,
            isWorkoutInProgress: isWorkoutInProgress,
            preferences: preferences
        )
    }

    private func flushPendingPrompt() -> Bool {
        guard let pending = pendingPrompt else { return false }
        pendingPrompt = nil
        _ = performConsiderPrompt(
            personalRecordCount: pending.personalRecordCount,
            completedSessionCount: pending.completedSessionCount,
            isOnboarding: pending.isOnboarding,
            isPaywallPresented: pending.isPaywallPresented,
            isWorkoutInProgress: pending.isWorkoutInProgress,
            preferences: pending.preferences
        )
        return true
    }

    private func performConsiderPrompt(
        personalRecordCount: Int,
        completedSessionCount: Int,
        isOnboarding: Bool,
        isPaywallPresented: Bool,
        isWorkoutInProgress: Bool,
        preferences: UserPreferences
    ) -> Bool {
        _ = preferences.registerFirstPersonalRecordIfNeeded(
            personalRecordCount: personalRecordCount
        )
        let moment = now()
        let context = AppStoreReviewPromptContext(
            completedSessionCount: completedSessionCount,
            personalRecordCount: personalRecordCount,
            isFirstLaunch: preferences.isFirstLaunch,
            isOnboarding: isOnboarding,
            isPaywallPresented: isPaywallPresented,
            hasFailedPurchase: preferences.hasUnresolvedPurchaseFailure,
            isWorkoutInProgress: isWorkoutInProgress,
            lastPromptAt: preferences.lastAppStoreReviewPromptAt,
            lastUserVisibleErrorAt: preferences.lastUserVisibleErrorAt,
            lastPaywallDismissedAt: preferences.lastPaywallDismissedWithoutPurchaseAt,
            lastCrashDetectedAt: preferences.lastCrashDetectedAt,
            promptHistory: preferences.appStoreReviewPromptHistory(now: moment),
            now: moment
        )
        guard let trigger = AppStoreReviewPromptPolicy.trigger(for: context) else { return false }
        guard requester.requestReview() else { return false }
        preferences.recordAppStoreReviewPrompt(at: moment)
        analytics.track(.reviewPromptShown, properties: ["reason": trigger.rawValue])
        if FitLogUITestLaunch.shouldSurfaceReviewPrompt {
            FitLogUITestReviewProbe.lastReason = trigger.rawValue
            NotificationCenter.default.post(
                name: .fitlogUITestReviewPrompted,
                object: nil,
                userInfo: [FitLogUITestLaunch.reviewProbeReasonKey: trigger.rawValue]
            )
        }
        return true
    }
}

@MainActor
enum AppStoreReviewPrompting {
    static let live: AppStoreReviewPromptCoordinator = {
        let requester: any AppStoreReviewRequesting = FitLogUITestLaunch.shouldSurfaceReviewPrompt
            ? UITestSurfaceReviewRequester()
            : StoreKitAppStoreReviewRequester()
        return AppStoreReviewPromptCoordinator(
            requester: requester,
            analytics: AnalyticsService.shared
        )
    }()
}

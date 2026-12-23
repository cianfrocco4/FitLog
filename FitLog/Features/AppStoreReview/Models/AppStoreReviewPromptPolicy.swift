//
//  AppStoreReviewPromptPolicy.swift
//  FitLog
//
//  Pure eligibility for the in-app App Store review prompt.
//

import Foundation

enum AppStoreReviewPromptTrigger: String, Equatable, Sendable {
    case completedSession = "completed_session"
    case personalRecord = "personal_record"
}

struct AppStoreReviewPromptContext: Equatable, Sendable {
    var completedSessionCount: Int
    var personalRecordCount: Int
    var isFirstLaunch: Bool
    var isOnboarding: Bool
    var isPaywallPresented: Bool
    var hasFailedPurchase: Bool
    var isWorkoutInProgress: Bool
    var lastPromptAt: Date?
    var lastUserVisibleErrorAt: Date?
    var lastPaywallDismissedAt: Date?
    var lastCrashDetectedAt: Date?
    var promptHistory: [Date]
    var now: Date
}

enum AppStoreReviewPromptPolicy {
    /// Completed workouts required before a session-count prompt. Later sessions stay eligible.
    static let minimumCompletedSessions = 3

    /// Suppress repeat prompts for about 120 days (measured as 24-hour days).
    static let cooldownDays = 120

    static let cooldownInterval: TimeInterval = TimeInterval(cooldownDays) * 24 * 60 * 60

    /// Recent user-visible error or paywall dismissal blocks a prompt for 24 hours.
    static let recentNegativeInterval: TimeInterval = 24 * 60 * 60

    /// A detected crash blocks a prompt for 7 days.
    static let recentCrashInterval: TimeInterval = 7 * 24 * 60 * 60

    /// Rolling window and maximum prompts inside that window.
    static let rollingCapDays = 365
    static let rollingCapInterval: TimeInterval = TimeInterval(rollingCapDays) * 24 * 60 * 60
    static let rollingCapLimit = 3

    enum SuppressionReason: String, Equatable, Sendable {
        case firstLaunch = "first_launch"
        case onboarding
        case paywall
        case failedPurchase = "failed_purchase"
        case workoutInProgress = "workout_in_progress"
        case recentError = "recent_error"
        case recentPaywallDismissal = "recent_paywall_dismissal"
        case recentCrash = "recent_crash"
        case cooldown
        case rollingCap = "rolling_cap"
    }

    static func isCooldownActive(lastPromptAt: Date?, now: Date) -> Bool {
        guard let lastPromptAt else { return false }
        return now.timeIntervalSince(lastPromptAt) < cooldownInterval
    }

    /// Drops prompts older than the rolling 365-day window and keeps at most three.
    static func prunedPromptHistory(_ history: [Date], now: Date) -> [Date] {
        let recent = history
            .filter { now.timeIntervalSince($0) < rollingCapInterval }
            .sorted()
        if recent.count <= rollingCapLimit {
            return recent
        }
        return Array(recent.suffix(rollingCapLimit))
    }

    /// History used for cooldown and the rolling cap. Seeds from the legacy last-prompt date when empty.
    static func effectivePromptHistory(
        history: [Date],
        lastPromptAt: Date?,
        now: Date
    ) -> [Date] {
        let pruned = prunedPromptHistory(history, now: now)
        if pruned.isEmpty, let lastPromptAt {
            return prunedPromptHistory([lastPromptAt], now: now)
        }
        return pruned
    }

    static func isEligible(_ context: AppStoreReviewPromptContext) -> Bool {
        trigger(for: context) != nil
    }

    /// Why a prompt is blocked. Nil when no negative-state rule applies.
    static func suppressionReason(for context: AppStoreReviewPromptContext) -> SuppressionReason? {
        if context.isFirstLaunch { return .firstLaunch }
        if context.isOnboarding { return .onboarding }
        if context.isPaywallPresented { return .paywall }
        if context.hasFailedPurchase { return .failedPurchase }
        if context.isWorkoutInProgress { return .workoutInProgress }
        if isRecent(context.lastUserVisibleErrorAt, within: recentNegativeInterval, now: context.now) {
            return .recentError
        }
        if isRecent(context.lastPaywallDismissedAt, within: recentNegativeInterval, now: context.now) {
            return .recentPaywallDismissal
        }
        if isRecent(context.lastCrashDetectedAt, within: recentCrashInterval, now: context.now) {
            return .recentCrash
        }

        let history = effectivePromptHistory(
            history: context.promptHistory,
            lastPromptAt: context.lastPromptAt,
            now: context.now
        )
        let lastPrompt = history.last ?? context.lastPromptAt
        if isCooldownActive(lastPromptAt: lastPrompt, now: context.now) {
            return .cooldown
        }
        if history.count >= rollingCapLimit {
            return .rollingCap
        }
        return nil
    }

    /// Positive moments are any new PR on this completion and the 3rd completed session (or later).
    /// When both are true, the PR reason wins. Suppressions and the cooldown win over both.
    static func trigger(for context: AppStoreReviewPromptContext) -> AppStoreReviewPromptTrigger? {
        guard suppressionReason(for: context) == nil else { return nil }

        if context.personalRecordCount > 0 {
            return .personalRecord
        }
        if context.completedSessionCount >= minimumCompletedSessions {
            return .completedSession
        }
        return nil
    }

    /// True when a paywall is already up, or this completion will offer the post-workout paywall.
    static func blocksForPaywall(
        paywallPresented: Bool,
        isPremium: Bool,
        hasSeenPostWorkoutPaywall: Bool,
        completedSessionCount: Int
    ) -> Bool {
        if paywallPresented { return true }
        return PremiumPromptPolicy.shouldPresentPostWorkoutPaywall(
            isPremium: isPremium,
            hasSeen: hasSeenPostWorkoutPaywall,
            completedCount: completedSessionCount
        )
    }

    private static func isRecent(_ date: Date?, within interval: TimeInterval, now: Date) -> Bool {
        guard let date else { return false }
        return now.timeIntervalSince(date) < interval
    }
}

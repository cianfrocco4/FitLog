//
//  AppStoreReviewPromptPolicy.swift
//  FitLog
//
//  Pure eligibility for the in-app App Store review prompt.
//

import Foundation

enum AppStoreReviewPromptTrigger: String, Equatable, Sendable {
    case completedSession = "completed_session"
    case firstPersonalRecord = "first_personal_record"
}

struct AppStoreReviewPromptContext: Equatable, Sendable {
    var completedSessionCount: Int
    var isFirstPersonalRecord: Bool
    var isFirstLaunch: Bool
    var isOnboarding: Bool
    var isPaywallPresented: Bool
    var hasFailedPurchase: Bool
    var lastPromptAt: Date?
    var now: Date
}

enum AppStoreReviewPromptPolicy {
    /// Completed workouts required before a session-count prompt. Later sessions stay eligible.
    static let minimumCompletedSessions = 3

    /// Suppress repeat prompts for about 120 days (measured as 24-hour days).
    static let cooldownDays = 120

    static let cooldownInterval: TimeInterval = TimeInterval(cooldownDays) * 24 * 60 * 60

    static func isCooldownActive(lastPromptAt: Date?, now: Date) -> Bool {
        guard let lastPromptAt else { return false }
        return now.timeIntervalSince(lastPromptAt) < cooldownInterval
    }

    static func isEligible(_ context: AppStoreReviewPromptContext) -> Bool {
        trigger(for: context) != nil
    }

    /// Positive moments are the 3rd completed session (or any later one) and the user's first PR.
    /// Exclusions and the cooldown win over both.
    static func trigger(for context: AppStoreReviewPromptContext) -> AppStoreReviewPromptTrigger? {
        guard !context.isFirstLaunch else { return nil }
        guard !context.isOnboarding else { return nil }
        guard !context.isPaywallPresented else { return nil }
        guard !context.hasFailedPurchase else { return nil }
        guard !isCooldownActive(lastPromptAt: context.lastPromptAt, now: context.now) else { return nil }

        if context.isFirstPersonalRecord {
            return .firstPersonalRecord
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
}

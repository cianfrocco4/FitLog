//
//  FunnelAnalyticsStore.swift
//  FitLog
//
//  Local funnel aggregator. Persists counts and timestamps in UserDefaults.
//  Dedupe keys are hashes or catalog tokens and are not part of the public snapshot.
//

import CryptoKit
import Foundation

enum FunnelStep: String, Codable, CaseIterable, Sendable {
    case onboardingCompleted = "onboarding_completed"
    case workoutLogged = "workout_logged"
    case paywallViewed = "paywall_viewed"
    case trialStarted = "trial_started"
    case reviewPromptShown = "review_prompt_shown"

    init?(event: AnalyticsEvent) {
        switch event {
        case .onboardingCompleted:
            self = .onboardingCompleted
        case .workoutLogged:
            self = .workoutLogged
        case .paywallViewed:
            self = .paywallViewed
        case .trialStarted:
            self = .trialStarted
        case .reviewPromptShown:
            self = .reviewPromptShown
        case .paywallShown, .paywallDismissed, .purchaseStarted, .purchaseCompleted,
             .subscriptionPurchased,
             .purchaseCancelled, .purchaseFailed, .aiBlockedByPaywall, .readinessViewed,
             .readinessAuthorized, .firstWorkoutLogged, .premiumCompAccessRefreshed,
             .restoreCompleted, .restoreFailed, .manageSubscriptionOpened, .onDeviceAIUsed,
             .onDeviceAIUnavailable, .aiRoutedCloudFallback:
            return nil
        }
    }
}

struct FunnelRecordResult: Equatable, Sendable {
    var accepted: Bool
    var count: Int
}

/// Public, inspectable funnel state. No dedupe keys and no user identifiers.
struct FunnelSnapshot: Codable, Equatable, Sendable {
    var onboardingCompletedCount: Int = 0
    var onboardingCompletedAt: Date?
    var onboardingPath: String?

    var workoutsLoggedCount: Int = 0
    var firstWorkoutLoggedAt: Date?
    var lastWorkoutLoggedAt: Date?

    var paywallViewedCount: Int = 0
    var firstPaywallViewedAt: Date?
    var lastPaywallViewedAt: Date?
    var lastPaywallFeature: String?
    var lastPaywallSource: String?

    var trialStartedCount: Int = 0
    var trialStartedAt: Date?
    var lastTrialStartedAt: Date?
    var lastTrialChannel: String?

    var reviewPromptShownCount: Int = 0
    var firstReviewPromptShownAt: Date?
    var lastReviewPromptShownAt: Date?
    var lastReviewSurface: String?

    static let empty = FunnelSnapshot()

    func count(for step: FunnelStep) -> Int {
        switch step {
        case .onboardingCompleted: return onboardingCompletedCount
        case .workoutLogged: return workoutsLoggedCount
        case .paywallViewed: return paywallViewedCount
        case .trialStarted: return trialStartedCount
        case .reviewPromptShown: return reviewPromptShownCount
        }
    }

    /// Steps in funnel order that have been recorded at least once.
    var reachedSteps: [FunnelStep] {
        FunnelStep.allCases.filter { count(for: $0) > 0 }
    }
}

enum FunnelDedupeKey {
    /// Truncated SHA-256. Stable for dedupe, not reversible to the session id in logs.
    static func digest(_ value: String) -> String {
        let hash = SHA256.hash(data: Data(value.utf8))
        return hash.prefix(8).map { String(format: "%02x", $0) }.joined()
    }
}

@MainActor
final class FunnelAnalyticsStore {
    static let storageKey = "fitlog.analytics.funnel.v1"

    private let defaults: UserDefaults
    private let workoutKeyLimit: Int
    private let trialKeyLimit: Int

    init(
        defaults: UserDefaults = .standard,
        workoutKeyLimit: Int = 64,
        trialKeyLimit: Int = 8
    ) {
        self.defaults = defaults
        self.workoutKeyLimit = max(1, workoutKeyLimit)
        self.trialKeyLimit = max(1, trialKeyLimit)
    }

    static func resetAll(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }

    var snapshot: FunnelSnapshot {
        load().snapshot
    }

    func record(
        event: AnalyticsEvent,
        properties: [String: String],
        dedupeKey: String?,
        now: Date,
        occurredAt: Date?
    ) -> FunnelRecordResult {
        guard let step = FunnelStep(event: event) else {
            return FunnelRecordResult(accepted: false, count: 0)
        }
        let safe = AnalyticsPrivacy.sanitize(event: event, properties: properties)
        var state = load()
        if isDuplicate(state: state, step: step, dedupeKey: dedupeKey) {
            return FunnelRecordResult(accepted: false, count: state.count(for: step))
        }

        let timestamp = occurredAt ?? now
        switch step {
        case .onboardingCompleted:
            state.onboardingCompletedCount += 1
            if state.onboardingCompletedAt == nil {
                state.onboardingCompletedAt = timestamp
            }
            if let path = safe["path"] {
                state.onboardingPath = path
            }
            state.onboardingDedupeKey = dedupeKey ?? "onboarding"
        case .workoutLogged:
            state.workoutsLoggedCount += 1
            if state.firstWorkoutLoggedAt == nil {
                state.firstWorkoutLoggedAt = timestamp
            }
            state.lastWorkoutLoggedAt = timestamp
            if let dedupeKey {
                state.workoutDedupeKeys.append(dedupeKey)
                trim(&state.workoutDedupeKeys, limit: workoutKeyLimit)
            }
        case .paywallViewed:
            state.paywallViewedCount += 1
            if state.firstPaywallViewedAt == nil {
                state.firstPaywallViewedAt = timestamp
            }
            state.lastPaywallViewedAt = timestamp
            if let feature = safe["feature"] {
                state.lastPaywallFeature = feature
            }
            if let source = safe["source"] {
                state.lastPaywallSource = source
            }
            if let dedupeKey {
                state.lastPaywallDedupeKey = dedupeKey
            }
        case .trialStarted:
            state.trialStartedCount += 1
            if state.trialStartedAt == nil {
                state.trialStartedAt = timestamp
            }
            state.lastTrialStartedAt = timestamp
            if let channel = safe["channel"] {
                state.lastTrialChannel = channel
            }
            state.trialDedupeKeys.append(dedupeKey ?? "trial|unspecified")
            trim(&state.trialDedupeKeys, limit: trialKeyLimit)
        case .reviewPromptShown:
            state.reviewPromptShownCount += 1
            if state.firstReviewPromptShownAt == nil {
                state.firstReviewPromptShownAt = timestamp
            }
            state.lastReviewPromptShownAt = timestamp
            if let surface = safe["surface"] ?? safe["reason"] {
                state.lastReviewSurface = surface
            }
        }

        save(state)
        return FunnelRecordResult(accepted: true, count: state.count(for: step))
    }

    private func isDuplicate(state: State, step: FunnelStep, dedupeKey: String?) -> Bool {
        switch step {
        case .onboardingCompleted:
            return state.onboardingCompletedCount > 0
        case .workoutLogged:
            guard let dedupeKey else { return false }
            return state.workoutDedupeKeys.contains(dedupeKey)
        case .paywallViewed:
            guard let dedupeKey else { return false }
            return state.lastPaywallDedupeKey == dedupeKey
        case .trialStarted:
            return state.trialDedupeKeys.contains(dedupeKey ?? "trial|unspecified")
        case .reviewPromptShown:
            return false
        }
    }

    private func trim(_ keys: inout [String], limit: Int) {
        let overflow = keys.count - limit
        if overflow > 0 {
            keys.removeFirst(overflow)
        }
    }

    private func load() -> State {
        guard let data = defaults.data(forKey: Self.storageKey) else { return State() }
        do {
            return try JSONDecoder().decode(State.self, from: data)
        } catch {
            return State()
        }
    }

    private func save(_ state: State) {
        guard let data = try? JSONEncoder().encode(state) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }

    private struct State: Codable, Equatable {
        var onboardingCompletedCount: Int = 0
        var onboardingCompletedAt: Date?
        var onboardingPath: String?
        var onboardingDedupeKey: String?

        var workoutsLoggedCount: Int = 0
        var firstWorkoutLoggedAt: Date?
        var lastWorkoutLoggedAt: Date?
        var workoutDedupeKeys: [String] = []

        var paywallViewedCount: Int = 0
        var firstPaywallViewedAt: Date?
        var lastPaywallViewedAt: Date?
        var lastPaywallFeature: String?
        var lastPaywallSource: String?
        var lastPaywallDedupeKey: String?

        var trialStartedCount: Int = 0
        var trialStartedAt: Date?
        var lastTrialStartedAt: Date?
        var lastTrialChannel: String?
        var trialDedupeKeys: [String] = []

        var reviewPromptShownCount: Int = 0
        var firstReviewPromptShownAt: Date?
        var lastReviewPromptShownAt: Date?
        var lastReviewSurface: String?

        var snapshot: FunnelSnapshot {
            FunnelSnapshot(
                onboardingCompletedCount: onboardingCompletedCount,
                onboardingCompletedAt: onboardingCompletedAt,
                onboardingPath: onboardingPath,
                workoutsLoggedCount: workoutsLoggedCount,
                firstWorkoutLoggedAt: firstWorkoutLoggedAt,
                lastWorkoutLoggedAt: lastWorkoutLoggedAt,
                paywallViewedCount: paywallViewedCount,
                firstPaywallViewedAt: firstPaywallViewedAt,
                lastPaywallViewedAt: lastPaywallViewedAt,
                lastPaywallFeature: lastPaywallFeature,
                lastPaywallSource: lastPaywallSource,
                trialStartedCount: trialStartedCount,
                trialStartedAt: trialStartedAt,
                lastTrialStartedAt: lastTrialStartedAt,
                lastTrialChannel: lastTrialChannel,
                reviewPromptShownCount: reviewPromptShownCount,
                firstReviewPromptShownAt: firstReviewPromptShownAt,
                lastReviewPromptShownAt: lastReviewPromptShownAt,
                lastReviewSurface: lastReviewSurface
            )
        }

        func count(for step: FunnelStep) -> Int {
            snapshot.count(for: step)
        }
    }
}

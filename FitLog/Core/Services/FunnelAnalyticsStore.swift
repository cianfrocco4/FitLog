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
    case onboardingStarted = "onboarding_started"
    case onboardingStepCompleted = "onboarding_step_completed"
    case onboardingCompleted = "onboarding_completed"
    case workoutLogged = "workout_logged"
    case paywallViewed = "paywall_viewed"
    case trialStarted = "trial_started"
    case trialRecapShown = "trial_recap_shown"
    case trialRecapAction = "trial_recap_action"
    case trialConvertedToPaid = "trial_converted_to_paid"
    case reviewPromptShown = "review_prompt_shown"
    case sharePreviewOpened = "share_preview_opened"
    case shareCompleted = "share_completed"

    init?(event: AnalyticsEvent) {
        switch event {
        case .onboardingStarted:
            self = .onboardingStarted
        case .onboardingStepCompleted:
            self = .onboardingStepCompleted
        case .onboardingCompleted:
            self = .onboardingCompleted
        case .workoutLogged:
            self = .workoutLogged
        case .paywallViewed:
            self = .paywallViewed
        case .trialStarted:
            self = .trialStarted
        case .trialRecapShown:
            self = .trialRecapShown
        case .trialRecapAction:
            self = .trialRecapAction
        case .trialConvertedToPaid:
            self = .trialConvertedToPaid
        case .reviewPromptShown:
            self = .reviewPromptShown
        case .sharePreviewOpened:
            self = .sharePreviewOpened
        case .shareCompleted:
            self = .shareCompleted
        case .paywallShown, .paywallDismissed, .paywallProductsLoaded, .paywallPurchaseCTAState,
             .paywallPlanSelected, .paywallRetryTapped, .purchaseStarted, .purchasePending,
             .purchaseCompleted, .subscriptionPurchased,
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
    var onboardingStartedCount: Int = 0
    var onboardingStartedAt: Date?
    var onboardingStepCompletedCount: Int = 0
    var lastOnboardingStep: String?

    var onboardingCompletedCount: Int = 0
    var onboardingCompletedAt: Date?
    var onboardingPath: String?
    var lastOnboardingDurationBucket: String?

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

    var trialRecapShownCount: Int = 0
    var lastTrialRecapShownAt: Date?
    var lastTrialRecapWillRenew: String?
    var trialRecapActionCount: Int = 0
    var lastTrialRecapAction: String?

    var trialConvertedToPaidCount: Int = 0
    var trialConvertedToPaidAt: Date?

    var reviewPromptShownCount: Int = 0
    var firstReviewPromptShownAt: Date?
    var lastReviewPromptShownAt: Date?
    var lastReviewSurface: String?

    var sharePreviewOpenedCount: Int = 0
    var lastSharePreviewOpenedAt: Date?
    var lastSharePreviewVariant: String?
    var lastSharePreviewFormat: String?

    var shareCompletedCount: Int = 0
    var lastShareCompletedAt: Date?
    var lastShareCompletedVariant: String?
    var lastShareCompletedFormat: String?
    var lastShareCompletedChannel: String?

    static let empty = FunnelSnapshot()

    func count(for step: FunnelStep) -> Int {
        switch step {
        case .onboardingStarted: return onboardingStartedCount
        case .onboardingStepCompleted: return onboardingStepCompletedCount
        case .onboardingCompleted: return onboardingCompletedCount
        case .workoutLogged: return workoutsLoggedCount
        case .paywallViewed: return paywallViewedCount
        case .trialStarted: return trialStartedCount
        case .trialRecapShown: return trialRecapShownCount
        case .trialRecapAction: return trialRecapActionCount
        case .trialConvertedToPaid: return trialConvertedToPaidCount
        case .reviewPromptShown: return reviewPromptShownCount
        case .sharePreviewOpened: return sharePreviewOpenedCount
        case .shareCompleted: return shareCompletedCount
        }
    }

    /// Steps in funnel order that have been recorded at least once.
    var reachedSteps: [FunnelStep] {
        FunnelStep.allCases.filter { count(for: $0) > 0 }
    }
}

extension FunnelSnapshot {
    enum CodingKeys: String, CodingKey {
        case onboardingStartedCount, onboardingStartedAt, onboardingStepCompletedCount, lastOnboardingStep
        case onboardingCompletedCount, onboardingCompletedAt, onboardingPath, lastOnboardingDurationBucket
        case workoutsLoggedCount, firstWorkoutLoggedAt, lastWorkoutLoggedAt
        case paywallViewedCount, firstPaywallViewedAt, lastPaywallViewedAt, lastPaywallFeature, lastPaywallSource
        case trialStartedCount, trialStartedAt, lastTrialStartedAt, lastTrialChannel
        case trialRecapShownCount, lastTrialRecapShownAt, lastTrialRecapWillRenew
        case trialRecapActionCount, lastTrialRecapAction
        case trialConvertedToPaidCount, trialConvertedToPaidAt
        case reviewPromptShownCount, firstReviewPromptShownAt, lastReviewPromptShownAt, lastReviewSurface
        case sharePreviewOpenedCount, lastSharePreviewOpenedAt, lastSharePreviewVariant, lastSharePreviewFormat
        case shareCompletedCount, lastShareCompletedAt, lastShareCompletedVariant, lastShareCompletedFormat
        case lastShareCompletedChannel
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        onboardingStartedCount = try c.decodeIfPresent(Int.self, forKey: .onboardingStartedCount) ?? 0
        onboardingStartedAt = try c.decodeIfPresent(Date.self, forKey: .onboardingStartedAt)
        onboardingStepCompletedCount = try c.decodeIfPresent(Int.self, forKey: .onboardingStepCompletedCount) ?? 0
        lastOnboardingStep = try c.decodeIfPresent(String.self, forKey: .lastOnboardingStep)
        onboardingCompletedCount = try c.decodeIfPresent(Int.self, forKey: .onboardingCompletedCount) ?? 0
        onboardingCompletedAt = try c.decodeIfPresent(Date.self, forKey: .onboardingCompletedAt)
        onboardingPath = try c.decodeIfPresent(String.self, forKey: .onboardingPath)
        lastOnboardingDurationBucket = try c.decodeIfPresent(String.self, forKey: .lastOnboardingDurationBucket)
        workoutsLoggedCount = try c.decodeIfPresent(Int.self, forKey: .workoutsLoggedCount) ?? 0
        firstWorkoutLoggedAt = try c.decodeIfPresent(Date.self, forKey: .firstWorkoutLoggedAt)
        lastWorkoutLoggedAt = try c.decodeIfPresent(Date.self, forKey: .lastWorkoutLoggedAt)
        paywallViewedCount = try c.decodeIfPresent(Int.self, forKey: .paywallViewedCount) ?? 0
        firstPaywallViewedAt = try c.decodeIfPresent(Date.self, forKey: .firstPaywallViewedAt)
        lastPaywallViewedAt = try c.decodeIfPresent(Date.self, forKey: .lastPaywallViewedAt)
        lastPaywallFeature = try c.decodeIfPresent(String.self, forKey: .lastPaywallFeature)
        lastPaywallSource = try c.decodeIfPresent(String.self, forKey: .lastPaywallSource)
        trialStartedCount = try c.decodeIfPresent(Int.self, forKey: .trialStartedCount) ?? 0
        trialStartedAt = try c.decodeIfPresent(Date.self, forKey: .trialStartedAt)
        lastTrialStartedAt = try c.decodeIfPresent(Date.self, forKey: .lastTrialStartedAt)
        lastTrialChannel = try c.decodeIfPresent(String.self, forKey: .lastTrialChannel)
        trialRecapShownCount = try c.decodeIfPresent(Int.self, forKey: .trialRecapShownCount) ?? 0
        lastTrialRecapShownAt = try c.decodeIfPresent(Date.self, forKey: .lastTrialRecapShownAt)
        lastTrialRecapWillRenew = try c.decodeIfPresent(String.self, forKey: .lastTrialRecapWillRenew)
        trialRecapActionCount = try c.decodeIfPresent(Int.self, forKey: .trialRecapActionCount) ?? 0
        lastTrialRecapAction = try c.decodeIfPresent(String.self, forKey: .lastTrialRecapAction)
        trialConvertedToPaidCount = try c.decodeIfPresent(Int.self, forKey: .trialConvertedToPaidCount) ?? 0
        trialConvertedToPaidAt = try c.decodeIfPresent(Date.self, forKey: .trialConvertedToPaidAt)
        reviewPromptShownCount = try c.decodeIfPresent(Int.self, forKey: .reviewPromptShownCount) ?? 0
        firstReviewPromptShownAt = try c.decodeIfPresent(Date.self, forKey: .firstReviewPromptShownAt)
        lastReviewPromptShownAt = try c.decodeIfPresent(Date.self, forKey: .lastReviewPromptShownAt)
        lastReviewSurface = try c.decodeIfPresent(String.self, forKey: .lastReviewSurface)
        sharePreviewOpenedCount = try c.decodeIfPresent(Int.self, forKey: .sharePreviewOpenedCount) ?? 0
        lastSharePreviewOpenedAt = try c.decodeIfPresent(Date.self, forKey: .lastSharePreviewOpenedAt)
        lastSharePreviewVariant = try c.decodeIfPresent(String.self, forKey: .lastSharePreviewVariant)
        lastSharePreviewFormat = try c.decodeIfPresent(String.self, forKey: .lastSharePreviewFormat)
        shareCompletedCount = try c.decodeIfPresent(Int.self, forKey: .shareCompletedCount) ?? 0
        lastShareCompletedAt = try c.decodeIfPresent(Date.self, forKey: .lastShareCompletedAt)
        lastShareCompletedVariant = try c.decodeIfPresent(String.self, forKey: .lastShareCompletedVariant)
        lastShareCompletedFormat = try c.decodeIfPresent(String.self, forKey: .lastShareCompletedFormat)
        lastShareCompletedChannel = try c.decodeIfPresent(String.self, forKey: .lastShareCompletedChannel)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(onboardingStartedCount, forKey: .onboardingStartedCount)
        try c.encodeIfPresent(onboardingStartedAt, forKey: .onboardingStartedAt)
        try c.encode(onboardingStepCompletedCount, forKey: .onboardingStepCompletedCount)
        try c.encodeIfPresent(lastOnboardingStep, forKey: .lastOnboardingStep)
        try c.encode(onboardingCompletedCount, forKey: .onboardingCompletedCount)
        try c.encodeIfPresent(onboardingCompletedAt, forKey: .onboardingCompletedAt)
        try c.encodeIfPresent(onboardingPath, forKey: .onboardingPath)
        try c.encodeIfPresent(lastOnboardingDurationBucket, forKey: .lastOnboardingDurationBucket)
        try c.encode(workoutsLoggedCount, forKey: .workoutsLoggedCount)
        try c.encodeIfPresent(firstWorkoutLoggedAt, forKey: .firstWorkoutLoggedAt)
        try c.encodeIfPresent(lastWorkoutLoggedAt, forKey: .lastWorkoutLoggedAt)
        try c.encode(paywallViewedCount, forKey: .paywallViewedCount)
        try c.encodeIfPresent(firstPaywallViewedAt, forKey: .firstPaywallViewedAt)
        try c.encodeIfPresent(lastPaywallViewedAt, forKey: .lastPaywallViewedAt)
        try c.encodeIfPresent(lastPaywallFeature, forKey: .lastPaywallFeature)
        try c.encodeIfPresent(lastPaywallSource, forKey: .lastPaywallSource)
        try c.encode(trialStartedCount, forKey: .trialStartedCount)
        try c.encodeIfPresent(trialStartedAt, forKey: .trialStartedAt)
        try c.encodeIfPresent(lastTrialStartedAt, forKey: .lastTrialStartedAt)
        try c.encodeIfPresent(lastTrialChannel, forKey: .lastTrialChannel)
        try c.encode(trialRecapShownCount, forKey: .trialRecapShownCount)
        try c.encodeIfPresent(lastTrialRecapShownAt, forKey: .lastTrialRecapShownAt)
        try c.encodeIfPresent(lastTrialRecapWillRenew, forKey: .lastTrialRecapWillRenew)
        try c.encode(trialRecapActionCount, forKey: .trialRecapActionCount)
        try c.encodeIfPresent(lastTrialRecapAction, forKey: .lastTrialRecapAction)
        try c.encode(trialConvertedToPaidCount, forKey: .trialConvertedToPaidCount)
        try c.encodeIfPresent(trialConvertedToPaidAt, forKey: .trialConvertedToPaidAt)
        try c.encode(reviewPromptShownCount, forKey: .reviewPromptShownCount)
        try c.encodeIfPresent(firstReviewPromptShownAt, forKey: .firstReviewPromptShownAt)
        try c.encodeIfPresent(lastReviewPromptShownAt, forKey: .lastReviewPromptShownAt)
        try c.encodeIfPresent(lastReviewSurface, forKey: .lastReviewSurface)
        try c.encode(sharePreviewOpenedCount, forKey: .sharePreviewOpenedCount)
        try c.encodeIfPresent(lastSharePreviewOpenedAt, forKey: .lastSharePreviewOpenedAt)
        try c.encodeIfPresent(lastSharePreviewVariant, forKey: .lastSharePreviewVariant)
        try c.encodeIfPresent(lastSharePreviewFormat, forKey: .lastSharePreviewFormat)
        try c.encode(shareCompletedCount, forKey: .shareCompletedCount)
        try c.encodeIfPresent(lastShareCompletedAt, forKey: .lastShareCompletedAt)
        try c.encodeIfPresent(lastShareCompletedVariant, forKey: .lastShareCompletedVariant)
        try c.encodeIfPresent(lastShareCompletedFormat, forKey: .lastShareCompletedFormat)
        try c.encodeIfPresent(lastShareCompletedChannel, forKey: .lastShareCompletedChannel)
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
        FunnelDailyCountStore.resetAll(defaults: defaults)
        TrialRecapDedupeStore.resetAll(defaults: defaults)
        TrialRecapNotificationScheduleStore.resetAll(defaults: defaults)
        TrialPeriodMemoryStore.resetAll(defaults: defaults)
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
        case .onboardingStarted:
            state.onboardingStartedCount += 1
            if state.onboardingStartedAt == nil {
                state.onboardingStartedAt = timestamp
            }
            state.onboardingStartedDedupeKey = dedupeKey ?? "onboarding_started"
        case .onboardingStepCompleted:
            state.onboardingStepCompletedCount += 1
            if let stepToken = safe["step"] {
                state.lastOnboardingStep = stepToken
            }
            if let dedupeKey {
                state.onboardingStepDedupeKeys.append(dedupeKey)
                trim(&state.onboardingStepDedupeKeys, limit: 32)
            }
        case .onboardingCompleted:
            state.onboardingCompletedCount += 1
            if state.onboardingCompletedAt == nil {
                state.onboardingCompletedAt = timestamp
            }
            if let path = safe["path"] {
                state.onboardingPath = path
            }
            if let bucket = safe["duration_bucket"] {
                state.lastOnboardingDurationBucket = bucket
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
        case .trialRecapShown:
            state.trialRecapShownCount += 1
            state.lastTrialRecapShownAt = timestamp
            if let willRenew = safe["will_renew"] {
                state.lastTrialRecapWillRenew = willRenew
            }
            state.trialRecapDedupeKeys.append(dedupeKey ?? "trial_recap|unspecified")
            trim(&state.trialRecapDedupeKeys, limit: trialKeyLimit)
        case .trialRecapAction:
            state.trialRecapActionCount += 1
            if let action = safe["action"] {
                state.lastTrialRecapAction = action
            }
        case .trialConvertedToPaid:
            state.trialConvertedToPaidCount += 1
            if state.trialConvertedToPaidAt == nil {
                state.trialConvertedToPaidAt = timestamp
            }
            state.trialConversionDedupeKeys.append(dedupeKey ?? "trial_convert|unspecified")
            trim(&state.trialConversionDedupeKeys, limit: trialKeyLimit)
        case .reviewPromptShown:
            state.reviewPromptShownCount += 1
            if state.firstReviewPromptShownAt == nil {
                state.firstReviewPromptShownAt = timestamp
            }
            state.lastReviewPromptShownAt = timestamp
            if let surface = safe["surface"] ?? safe["reason"] {
                state.lastReviewSurface = surface
            }
        case .sharePreviewOpened:
            state.sharePreviewOpenedCount += 1
            state.lastSharePreviewOpenedAt = timestamp
            if let variant = safe["variant"] {
                state.lastSharePreviewVariant = variant
            }
            if let format = safe["format"] {
                state.lastSharePreviewFormat = format
            }
        case .shareCompleted:
            state.shareCompletedCount += 1
            state.lastShareCompletedAt = timestamp
            if let variant = safe["variant"] {
                state.lastShareCompletedVariant = variant
            }
            if let format = safe["format"] {
                state.lastShareCompletedFormat = format
            }
            if let channel = safe["channel"] {
                state.lastShareCompletedChannel = channel
            }
        }

        save(state)
        return FunnelRecordResult(accepted: true, count: state.count(for: step))
    }

    private func isDuplicate(state: State, step: FunnelStep, dedupeKey: String?) -> Bool {
        switch step {
        case .onboardingStarted:
            return state.onboardingStartedCount > 0
        case .onboardingStepCompleted:
            guard let dedupeKey else { return false }
            return state.onboardingStepDedupeKeys.contains(dedupeKey)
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
        case .trialRecapShown:
            return state.trialRecapDedupeKeys.contains(dedupeKey ?? "trial_recap|unspecified")
        case .trialRecapAction:
            return false
        case .trialConvertedToPaid:
            return state.trialConversionDedupeKeys.contains(dedupeKey ?? "trial_convert|unspecified")
        case .reviewPromptShown:
            return false
        case .sharePreviewOpened:
            return false
        case .shareCompleted:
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
        var onboardingStartedCount: Int = 0
        var onboardingStartedAt: Date?
        var onboardingStartedDedupeKey: String?
        var onboardingStepCompletedCount: Int = 0
        var lastOnboardingStep: String?
        var onboardingStepDedupeKeys: [String] = []

        var onboardingCompletedCount: Int = 0
        var onboardingCompletedAt: Date?
        var onboardingPath: String?
        var lastOnboardingDurationBucket: String?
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

        var trialRecapShownCount: Int = 0
        var lastTrialRecapShownAt: Date?
        var lastTrialRecapWillRenew: String?
        var trialRecapDedupeKeys: [String] = []
        var trialRecapActionCount: Int = 0
        var lastTrialRecapAction: String?

        var trialConvertedToPaidCount: Int = 0
        var trialConvertedToPaidAt: Date?
        var trialConversionDedupeKeys: [String] = []

        var reviewPromptShownCount: Int = 0
        var firstReviewPromptShownAt: Date?
        var lastReviewPromptShownAt: Date?
        var lastReviewSurface: String?

        var sharePreviewOpenedCount: Int = 0
        var lastSharePreviewOpenedAt: Date?
        var lastSharePreviewVariant: String?
        var lastSharePreviewFormat: String?

        var shareCompletedCount: Int = 0
        var lastShareCompletedAt: Date?
        var lastShareCompletedVariant: String?
        var lastShareCompletedFormat: String?
        var lastShareCompletedChannel: String?

        init() {}

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            onboardingStartedCount = try c.decodeIfPresent(Int.self, forKey: .onboardingStartedCount) ?? 0
            onboardingStartedAt = try c.decodeIfPresent(Date.self, forKey: .onboardingStartedAt)
            onboardingStartedDedupeKey = try c.decodeIfPresent(String.self, forKey: .onboardingStartedDedupeKey)
            onboardingStepCompletedCount = try c.decodeIfPresent(Int.self, forKey: .onboardingStepCompletedCount) ?? 0
            lastOnboardingStep = try c.decodeIfPresent(String.self, forKey: .lastOnboardingStep)
            onboardingStepDedupeKeys = try c.decodeIfPresent([String].self, forKey: .onboardingStepDedupeKeys) ?? []
            onboardingCompletedCount = try c.decodeIfPresent(Int.self, forKey: .onboardingCompletedCount) ?? 0
            onboardingCompletedAt = try c.decodeIfPresent(Date.self, forKey: .onboardingCompletedAt)
            onboardingPath = try c.decodeIfPresent(String.self, forKey: .onboardingPath)
            lastOnboardingDurationBucket = try c.decodeIfPresent(String.self, forKey: .lastOnboardingDurationBucket)
            onboardingDedupeKey = try c.decodeIfPresent(String.self, forKey: .onboardingDedupeKey)
            workoutsLoggedCount = try c.decodeIfPresent(Int.self, forKey: .workoutsLoggedCount) ?? 0
            firstWorkoutLoggedAt = try c.decodeIfPresent(Date.self, forKey: .firstWorkoutLoggedAt)
            lastWorkoutLoggedAt = try c.decodeIfPresent(Date.self, forKey: .lastWorkoutLoggedAt)
            workoutDedupeKeys = try c.decodeIfPresent([String].self, forKey: .workoutDedupeKeys) ?? []
            paywallViewedCount = try c.decodeIfPresent(Int.self, forKey: .paywallViewedCount) ?? 0
            firstPaywallViewedAt = try c.decodeIfPresent(Date.self, forKey: .firstPaywallViewedAt)
            lastPaywallViewedAt = try c.decodeIfPresent(Date.self, forKey: .lastPaywallViewedAt)
            lastPaywallFeature = try c.decodeIfPresent(String.self, forKey: .lastPaywallFeature)
            lastPaywallSource = try c.decodeIfPresent(String.self, forKey: .lastPaywallSource)
            lastPaywallDedupeKey = try c.decodeIfPresent(String.self, forKey: .lastPaywallDedupeKey)
            trialStartedCount = try c.decodeIfPresent(Int.self, forKey: .trialStartedCount) ?? 0
            trialStartedAt = try c.decodeIfPresent(Date.self, forKey: .trialStartedAt)
            lastTrialStartedAt = try c.decodeIfPresent(Date.self, forKey: .lastTrialStartedAt)
            lastTrialChannel = try c.decodeIfPresent(String.self, forKey: .lastTrialChannel)
            trialDedupeKeys = try c.decodeIfPresent([String].self, forKey: .trialDedupeKeys) ?? []
            trialRecapShownCount = try c.decodeIfPresent(Int.self, forKey: .trialRecapShownCount) ?? 0
            lastTrialRecapShownAt = try c.decodeIfPresent(Date.self, forKey: .lastTrialRecapShownAt)
            lastTrialRecapWillRenew = try c.decodeIfPresent(String.self, forKey: .lastTrialRecapWillRenew)
            trialRecapDedupeKeys = try c.decodeIfPresent([String].self, forKey: .trialRecapDedupeKeys) ?? []
            trialRecapActionCount = try c.decodeIfPresent(Int.self, forKey: .trialRecapActionCount) ?? 0
            lastTrialRecapAction = try c.decodeIfPresent(String.self, forKey: .lastTrialRecapAction)
            trialConvertedToPaidCount = try c.decodeIfPresent(Int.self, forKey: .trialConvertedToPaidCount) ?? 0
            trialConvertedToPaidAt = try c.decodeIfPresent(Date.self, forKey: .trialConvertedToPaidAt)
            trialConversionDedupeKeys = try c.decodeIfPresent([String].self, forKey: .trialConversionDedupeKeys) ?? []
            reviewPromptShownCount = try c.decodeIfPresent(Int.self, forKey: .reviewPromptShownCount) ?? 0
            firstReviewPromptShownAt = try c.decodeIfPresent(Date.self, forKey: .firstReviewPromptShownAt)
            lastReviewPromptShownAt = try c.decodeIfPresent(Date.self, forKey: .lastReviewPromptShownAt)
            lastReviewSurface = try c.decodeIfPresent(String.self, forKey: .lastReviewSurface)
            sharePreviewOpenedCount = try c.decodeIfPresent(Int.self, forKey: .sharePreviewOpenedCount) ?? 0
            lastSharePreviewOpenedAt = try c.decodeIfPresent(Date.self, forKey: .lastSharePreviewOpenedAt)
            lastSharePreviewVariant = try c.decodeIfPresent(String.self, forKey: .lastSharePreviewVariant)
            lastSharePreviewFormat = try c.decodeIfPresent(String.self, forKey: .lastSharePreviewFormat)
            shareCompletedCount = try c.decodeIfPresent(Int.self, forKey: .shareCompletedCount) ?? 0
            lastShareCompletedAt = try c.decodeIfPresent(Date.self, forKey: .lastShareCompletedAt)
            lastShareCompletedVariant = try c.decodeIfPresent(String.self, forKey: .lastShareCompletedVariant)
            lastShareCompletedFormat = try c.decodeIfPresent(String.self, forKey: .lastShareCompletedFormat)
            lastShareCompletedChannel = try c.decodeIfPresent(String.self, forKey: .lastShareCompletedChannel)
        }

        var snapshot: FunnelSnapshot {
            FunnelSnapshot(
                onboardingStartedCount: onboardingStartedCount,
                onboardingStartedAt: onboardingStartedAt,
                onboardingStepCompletedCount: onboardingStepCompletedCount,
                lastOnboardingStep: lastOnboardingStep,
                onboardingCompletedCount: onboardingCompletedCount,
                onboardingCompletedAt: onboardingCompletedAt,
                onboardingPath: onboardingPath,
                lastOnboardingDurationBucket: lastOnboardingDurationBucket,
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
                trialRecapShownCount: trialRecapShownCount,
                lastTrialRecapShownAt: lastTrialRecapShownAt,
                lastTrialRecapWillRenew: lastTrialRecapWillRenew,
                trialRecapActionCount: trialRecapActionCount,
                lastTrialRecapAction: lastTrialRecapAction,
                trialConvertedToPaidCount: trialConvertedToPaidCount,
                trialConvertedToPaidAt: trialConvertedToPaidAt,
                reviewPromptShownCount: reviewPromptShownCount,
                firstReviewPromptShownAt: firstReviewPromptShownAt,
                lastReviewPromptShownAt: lastReviewPromptShownAt,
                lastReviewSurface: lastReviewSurface,
                sharePreviewOpenedCount: sharePreviewOpenedCount,
                lastSharePreviewOpenedAt: lastSharePreviewOpenedAt,
                lastSharePreviewVariant: lastSharePreviewVariant,
                lastSharePreviewFormat: lastSharePreviewFormat,
                shareCompletedCount: shareCompletedCount,
                lastShareCompletedAt: lastShareCompletedAt,
                lastShareCompletedVariant: lastShareCompletedVariant,
                lastShareCompletedFormat: lastShareCompletedFormat,
                lastShareCompletedChannel: lastShareCompletedChannel
            )
        }

        func count(for step: FunnelStep) -> Int {
            snapshot.count(for: step)
        }
    }
}

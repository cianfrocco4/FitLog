//
//  AnalyticsService.swift
//  FitLog
//
//  On-device product analytics. Funnel milestones stay on this device
//  except anonymous daily paywall totals uploaded by FunnelCountsUploader.
//  Counters and short categorical tokens only. No user id, no ad id,
//  and no third-party analytics SDK.
//

import Foundation
import os

enum AnalyticsEvent: String, Sendable {
    case paywallShown = "paywall_shown"
    case paywallDismissed = "paywall_dismissed"
    case paywallProductsLoaded = "paywall_products_loaded"
    case paywallPurchaseCTAState = "paywall_purchase_cta_state"
    case paywallPlanSelected = "paywall_plan_selected"
    case paywallRetryTapped = "paywall_retry_tapped"
    case purchaseStarted = "purchase_started"
    case purchasePending = "purchase_pending"
    case purchaseCompleted = "purchase_completed"
    /// Successful subscription purchase. Carries `source` and `plan` only.
    case subscriptionPurchased = "subscription_purchased"
    case purchaseCancelled = "purchase_cancelled"
    case purchaseFailed = "purchase_failed"
    case aiBlockedByPaywall = "ai_blocked_by_paywall"
    case readinessViewed = "readiness_viewed"
    case readinessAuthorized = "readiness_authorized"
    case firstWorkoutLogged = "first_workout_logged"
    case premiumCompAccessRefreshed = "premium_comp_access_refreshed"
    case restoreCompleted = "restore_completed"
    case restoreFailed = "restore_failed"
    case manageSubscriptionOpened = "manage_subscription_opened"
    case onDeviceAIUsed = "on_device_ai_used"
    case onDeviceAIUnavailable = "on_device_ai_unavailable"
    case aiRoutedCloudFallback = "ai_routed_cloud_fallback"

    /// Privacy-safe funnel. These never leave the device.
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
}

/// Coarse onboarding duration. Categorical only — never a raw timestamp pair.
enum OnboardingDurationBucket: String, Sendable, Equatable {
    case under30s = "under_30s"
    case from30to45s = "30_to_45s"
    case from45to90s = "45_to_90s"
    case over90s = "over_90s"

    /// `<45s` funnel target uses `under_30s` and `30_to_45s`.
    static func bucket(for duration: TimeInterval) -> OnboardingDurationBucket {
        let seconds = max(0, duration)
        if seconds < 30 { return .under30s }
        if seconds < 45 { return .from30to45s }
        if seconds <= 90 { return .from45to90s }
        return .over90s
    }

    static func isUnderFortyFiveSeconds(_ duration: TimeInterval) -> Bool {
        duration >= 0 && duration < 45
    }
}

enum TrialRecapAnalyticsAction: String, Sendable, Equatable {
    case dismissed
    case viewPlans = "view_plans"
    case manageSubscription = "manage_subscription"
    case keepPremium = "keep_premium"
}

/// How the user left onboarding. Categorical only — never a name or account id.
enum OnboardingCompletionPath: String, Sendable, Equatable {
    case skip
    case explore
    case planWeek = "plan_week"
    case logWorkout = "log_workout"
    case csvImport = "csv_import"
}

/// Dispatch seam for on-device analytics.
///
/// Sinks must stay on device. Do not add advertising, attribution, or
/// third-party analytics SDKs — that would change App Privacy labels.
@MainActor
protocol AnalyticsSink: AnyObject {
    func track(_ event: AnalyticsEvent, properties: [String: String])
}

@MainActor
final class LoggerAnalyticsSink: AnalyticsSink {
    private let log = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.fitlog",
        category: "Analytics"
    )

    func track(_ event: AnalyticsEvent, properties: [String: String]) {
        if properties.isEmpty {
            log.info("event=\(event.rawValue, privacy: .public)")
        } else {
            let props = properties
                .sorted { $0.key < $1.key }
                .map { "\($0.key)=\($0.value)" }
                .joined(separator: ", ")
            log.info("event=\(event.rawValue, privacy: .public) \(props, privacy: .public)")
        }
    }
}

/// Forwards one event to every installed sink. Add sinks here instead of
/// calling a second analytics client from feature code.
@MainActor
final class MultiplexAnalyticsSink: AnalyticsSink {
    private(set) var sinks: [any AnalyticsSink]

    init(sinks: [any AnalyticsSink]) {
        self.sinks = sinks
    }

    func add(_ sink: any AnalyticsSink) {
        sinks.append(sink)
    }

    func track(_ event: AnalyticsEvent, properties: [String: String]) {
        for sink in sinks {
            sink.track(event, properties: properties)
        }
    }
}

@MainActor
final class AnalyticsService {
    static let shared = AnalyticsService(
        sink: MultiplexAnalyticsSink(sinks: [LoggerAnalyticsSink()])
    )

    var sink: any AnalyticsSink

    private let funnelStore: FunnelAnalyticsStore
    private let dailyCountStore: FunnelDailyCountStore
    private let now: @MainActor () -> Date
    private let funnelLog = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.fitlog",
        category: "Funnel"
    )

    /// `store` and `now` default to nil because default-argument expressions are
    /// type-checked in a nonisolated context. The `@MainActor` store is created in the body.
    init(
        sink: any AnalyticsSink,
        store: FunnelAnalyticsStore? = nil,
        dailyCountStore: FunnelDailyCountStore? = nil,
        now: (@MainActor () -> Date)? = nil
    ) {
        self.sink = sink
        self.funnelStore = store ?? FunnelAnalyticsStore()
        self.dailyCountStore = dailyCountStore ?? FunnelDailyCountStore()
        self.now = now ?? { Date() }
    }

    /// Inspectable on-device funnel. Counts and timestamps only.
    var funnelSnapshot: FunnelSnapshot {
        funnelStore.snapshot
    }

    func track(_ event: AnalyticsEvent, properties: [String: String] = [:]) {
        _ = emit(event, properties: properties, dedupeKey: nil, occurredAt: nil)
    }

    @discardableResult
    func trackOnboardingStarted() -> Bool {
        emit(
            .onboardingStarted,
            properties: [:],
            dedupeKey: "onboarding_started",
            occurredAt: nil
        )
    }

    @discardableResult
    func trackOnboardingStepCompleted(step: String) -> Bool {
        let token = AnalyticsPrivacy.safeToken(step) ?? "unknown"
        return emit(
            .onboardingStepCompleted,
            properties: ["step": token],
            dedupeKey: "onboarding_step|\(token)",
            occurredAt: nil
        )
    }

    @discardableResult
    func trackOnboardingCompleted(path: OnboardingCompletionPath) -> Bool {
        trackOnboardingCompleted(path: path, duration: nil)
    }

    @discardableResult
    func trackOnboardingCompleted(path: OnboardingCompletionPath, duration: TimeInterval?) -> Bool {
        var properties = ["path": path.rawValue]
        if let duration {
            properties["duration_bucket"] = OnboardingDurationBucket.bucket(for: duration).rawValue
        }
        return emit(
            .onboardingCompleted,
            properties: properties,
            dedupeKey: "onboarding",
            occurredAt: nil
        )
    }

    @discardableResult
    func trackTrialRecapShown(willRenew: Bool, dedupeKey: String) -> Bool {
        emit(
            .trialRecapShown,
            properties: ["will_renew": willRenew ? "true" : "false"],
            dedupeKey: dedupeKey,
            occurredAt: nil
        )
    }

    @discardableResult
    func trackTrialRecapAction(_ action: TrialRecapAnalyticsAction) -> Bool {
        emit(
            .trialRecapAction,
            properties: ["action": action.rawValue],
            dedupeKey: nil,
            occurredAt: nil
        )
    }

    @discardableResult
    func trackTrialConvertedToPaid(_ observation: TrialConversionObservation) -> Bool {
        emit(
            .trialConvertedToPaid,
            properties: [:],
            dedupeKey: observation.dedupeKey,
            occurredAt: observation.convertedAt
        )
    }

    /// Counts a newly completed workout. The session id is hashed for local
    /// dedupe and is not stored or logged.
    @discardableResult
    func trackWorkoutLogged(sessionID: UUID) -> Bool {
        emit(
            .workoutLogged,
            properties: [:],
            dedupeKey: FunnelDedupeKey.digest(sessionID.uuidString),
            occurredAt: nil
        )
    }

    /// Funnel counterpart of `paywall_shown`. Same presentation id is counted once.
    @discardableResult
    func trackPaywallViewed(feature: String?, source: String?, presentationID: String) -> Bool {
        var properties: [String: String] = [:]
        if let feature, !feature.isEmpty {
            properties["feature"] = feature
        }
        if let source, !source.isEmpty {
            properties["source"] = source
        }
        let trimmed = presentationID.trimmingCharacters(in: .whitespacesAndNewlines)
        let dedupeKey = trimmed.isEmpty ? nil : "paywall|\(FunnelDedupeKey.digest(trimmed))"
        return emit(.paywallViewed, properties: properties, dedupeKey: dedupeKey, occurredAt: nil)
    }

    @discardableResult
    func trackTrialStarted(_ observation: TrialStartObservation, source: String? = nil) -> Bool {
        var properties: [String: String] = ["channel": observation.channel.rawValue]
        if let source, !source.isEmpty {
            properties["source"] = source
        }
        return emit(
            .trialStarted,
            properties: properties,
            dedupeKey: observation.dedupeKey,
            occurredAt: observation.startedAt
        )
    }

    /// Records `review_prompt_shown` when a system review prompt is requested.
    ///
    /// `AppStoreReviewPromptCoordinator` is the live `requestReview` call site and
    /// emits `review_prompt_shown` with a `reason` token. This helper remains for
    /// funnel tests and any extra surface that needs a categorical `surface` token.
    /// Emails, user ids, and free-form text are dropped before the event is stored or logged.
    @discardableResult
    func trackReviewPromptShown(surface: String) -> Bool {
        emit(.reviewPromptShown, properties: ["surface": surface], dedupeKey: nil, occurredAt: nil)
    }

    @discardableResult
    private func emit(
        _ event: AnalyticsEvent,
        properties: [String: String],
        dedupeKey: String?,
        occurredAt: Date?
    ) -> Bool {
        let safe = AnalyticsPrivacy.sanitize(event: event, properties: properties)
        guard FunnelStep(event: event) != nil else {
            dailyCountStore.record(event: event, properties: safe, now: now())
            sink.track(event, properties: safe)
            return true
        }
        let result = funnelStore.record(
            event: event,
            properties: safe,
            dedupeKey: dedupeKey,
            now: now(),
            occurredAt: occurredAt
        )
        guard result.accepted else { return false }

        dailyCountStore.record(event: event, properties: safe, now: now())

        var outbound = safe
        outbound["count"] = String(result.count)
        let name = event.rawValue
        let count = result.count
        funnelLog.info("event=\(name, privacy: .public) count=\(count, privacy: .public)")
        sink.track(event, properties: outbound)
        return true
    }
}

extension AnalyticsService: AnalyticsSink {}

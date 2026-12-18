//
//  AnalyticsService.swift
//  FitLog
//
//  On-device product analytics. Funnel milestones stay on this device:
//  counters, timestamps, and short categorical tokens only. No user id,
//  no ad id, and no third-party analytics SDK.
//

import Foundation
import os

enum AnalyticsEvent: String, Sendable {
    case paywallShown = "paywall_shown"
    case paywallDismissed = "paywall_dismissed"
    case purchaseStarted = "purchase_started"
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
    case onboardingCompleted = "onboarding_completed"
    case workoutLogged = "workout_logged"
    case paywallViewed = "paywall_viewed"
    case trialStarted = "trial_started"
    case reviewPromptShown = "review_prompt_shown"
}

/// How the user left onboarding. Categorical only — never a name or account id.
enum OnboardingCompletionPath: String, Sendable, Equatable {
    case skip
    case explore
    case planWeek = "plan_week"
    case logWorkout = "log_workout"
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
        now: (@MainActor () -> Date)? = nil
    ) {
        self.sink = sink
        self.funnelStore = store ?? FunnelAnalyticsStore()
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
    func trackOnboardingCompleted(path: OnboardingCompletionPath) -> Bool {
        emit(
            .onboardingCompleted,
            properties: ["path": path.rawValue],
            dedupeKey: "onboarding",
            occurredAt: nil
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
    /// There is no `requestReview` call site yet. Call this once at the moment
    /// the prompt is shown, for example
    /// `AnalyticsService.shared.trackReviewPromptShown(surface: "post_workout")`.
    /// `surface` must be a short categorical token. Emails, user ids, and
    /// free-form text are dropped before the event is stored or logged.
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

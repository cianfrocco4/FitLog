//
//  OnboardingTelemetryTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
@MainActor
struct OnboardingTelemetryTests {

    @Test func sessionClock_startsOnceAndMeasuresElapsedDuration() {
        var clock = OnboardingSessionClock()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let firstStart = clock.markStarted(now: start)
        let secondStart = clock.markStarted(now: start.addingTimeInterval(8))
        #expect(firstStart)
        #expect(!secondStart)
        #expect(clock.elapsed(now: start.addingTimeInterval(41)) == 41)
        #expect(OnboardingDurationBucket.bucket(for: clock.elapsed(now: start.addingTimeInterval(41))) == .from30to45s)
    }

    @Test func stepTokens_arePrivacySafeAndMatchTheFunnel() {
        let steps = OnboardingTelemetryStep.allCases
        #expect(steps.map(\.rawValue) == [
            "welcome",
            "plan_week",
            "log_workout",
            "explore",
            "csv_import",
            "weekly_rhythm",
            "nagging_aches",
            "day1_preview"
        ])
        for step in steps {
            #expect(AnalyticsPrivacy.safeToken(step.rawValue) == step.rawValue)
        }
    }

    @Test func onboardingFunnel_recordsStartStepsAndDurationOnce() {
        let suiteName = "fitlog.tests.onboarding.telemetry.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let sink = OnboardingTelemetrySink()
        let store = FunnelAnalyticsStore(defaults: defaults)
        let service = AnalyticsService(
            sink: sink,
            store: store,
            now: { Date(timeIntervalSince1970: 1_800_000_000) }
        )

        var clock = OnboardingSessionClock()
        let startedAt = Date(timeIntervalSince1970: 1_800_000_000)
        let didStart = clock.markStarted(now: startedAt)
        #expect(didStart)
        #expect(service.trackOnboardingStarted())
        #expect(!service.trackOnboardingStarted())
        #expect(service.trackOnboardingStepCompleted(step: OnboardingTelemetryStep.welcome.rawValue))
        #expect(service.trackOnboardingStepCompleted(step: OnboardingTelemetryStep.planWeek.rawValue))
        #expect(service.trackOnboardingStepCompleted(step: OnboardingTelemetryStep.weeklyRhythm.rawValue))
        let duration = clock.elapsed(now: startedAt.addingTimeInterval(38))
        #expect(service.trackOnboardingCompleted(path: .planWeek, duration: duration))
        #expect(!service.trackOnboardingCompleted(path: .skip, duration: 12))

        #expect(sink.properties(for: .onboardingStarted) == [["count": "1"]])
        #expect(sink.properties(for: .onboardingStepCompleted).map { $0["step"] } == [
            "welcome",
            "plan_week",
            "weekly_rhythm"
        ])
        #expect(sink.properties(for: .onboardingCompleted) == [[
            "count": "1",
            "duration_bucket": "30_to_45s",
            "path": "plan_week"
        ]])
        #expect(service.funnelSnapshot.onboardingStartedCount == 1)
        #expect(service.funnelSnapshot.onboardingStepCompletedCount == 3)
        #expect(service.funnelSnapshot.lastOnboardingDurationBucket == "30_to_45s")
        #expect(service.funnelSnapshot.onboardingPath == "plan_week")
    }
}

@MainActor
private final class OnboardingTelemetrySink: AnalyticsSink {
    private(set) var events: [(event: AnalyticsEvent, properties: [String: String])] = []

    func track(_ event: AnalyticsEvent, properties: [String: String]) {
        events.append((event, properties))
    }

    func properties(for event: AnalyticsEvent) -> [[String: String]] {
        events.filter { $0.event == event }.map(\.properties)
    }
}

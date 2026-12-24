//
//  OnboardingTelemetry.swift
//  FitLog
//
//  Privacy-safe onboarding funnel tokens and elapsed-time tracking.
//

import Foundation

enum OnboardingTelemetryStep: String, CaseIterable, Sendable, Equatable {
    case welcome
    case planWeek = "plan_week"
    case logWorkout = "log_workout"
    case explore
    case csvImport = "csv_import"
    case weeklyRhythm = "weekly_rhythm"
}

/// One onboarding presentation. Start fires once; duration is measured from that start.
struct OnboardingSessionClock: Equatable, Sendable {
    private(set) var startedAt: Date?
    private(set) var didStart = false

    mutating func markStarted(now: Date) -> Bool {
        guard !didStart else { return false }
        didStart = true
        startedAt = now
        return true
    }

    func elapsed(now: Date) -> TimeInterval {
        guard let startedAt else { return 0 }
        return max(0, now.timeIntervalSince(startedAt))
    }
}

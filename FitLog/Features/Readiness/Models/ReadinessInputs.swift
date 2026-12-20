//
//  ReadinessInputs.swift
//  FitLog
//

import Foundation

struct ReadinessInputs: Equatable, Sendable {
    /// Overnight/morning-anchored HRV SDNN (ms).
    var hrvSDNNMs: Double?
    /// Overnight/morning-anchored 28-day median HRV (ms), excluding today.
    var hrvBaselineMs: Double?

    /// Overnight/morning-anchored resting heart rate (bpm).
    var restingHeartRateBpm: Double?
    /// Overnight/morning-anchored 28-day median resting HR (bpm), excluding today.
    var restingHeartRateBaselineBpm: Double?

    /// Overnight/morning-anchored sleep duration (hours) from last night's main session.
    var sleepHours: Double?
    /// Fraction of sleep in deep + REM (0...1) when available.
    var restorativeSleepFraction: Double?

    /// Hard sets from workouts finished in the 72 hours before today (working / drop / failure / AMRAP with reps).
    var recentHardSets: Int
    /// Typical hard sets in a 72h window from the 28 days before today.
    var typicalHardSets72h: Double

    static let empty = ReadinessInputs(
        hrvSDNNMs: nil,
        hrvBaselineMs: nil,
        restingHeartRateBpm: nil,
        restingHeartRateBaselineBpm: nil,
        sleepHours: nil,
        restorativeSleepFraction: nil,
        recentHardSets: 0,
        typicalHardSets72h: 12
    )

    /// True when Apple Health returned at least one recovery metric (read auth is intentionally opaque).
    var hasAnyHealthKitMetric: Bool {
        hrvSDNNMs != nil
            || hrvBaselineMs != nil
            || restingHeartRateBpm != nil
            || restingHeartRateBaselineBpm != nil
            || sleepHours != nil
    }
}

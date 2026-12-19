//
//  ReadinessScore.swift
//  FitLog
//

import Foundation

enum ReadinessBand: String, Codable, Sendable {
    case low
    case moderate
    case good
    case optimal

    var displayTitle: String {
        switch self {
        case .low: return "Low readiness"
        case .moderate: return "Moderate readiness"
        case .good: return "Good readiness"
        case .optimal: return "Optimal readiness"
        }
    }

    var coachingHint: String {
        switch self {
        case .low:
            return "Consider lighter volume, technique work, or an extra rest day."
        case .moderate:
            return "Train as planned but avoid pushing every set to failure."
        case .good:
            return "You're recovered enough for a solid training day."
        case .optimal:
            return "Great recovery — a strong day for key lifts or PR attempts."
        }
    }
}

struct ReadinessScore: Identifiable, Equatable, Sendable {
    let id: UUID
    let dayKey: String
    let computedAt: Date
    let score: Int
    let band: ReadinessBand
    let summary: String
    let components: [ReadinessComponent]

    var availableComponentCount: Int {
        components.filter(\.isAvailable).count
    }

    /// False for the unpublished placeholder (score 0, no measured components).
    var isMeasured: Bool {
        score > 0 || components.contains(where: \.isAvailable)
    }
}

extension ReadinessScore {
    static func placeholder(dayKey: String) -> ReadinessScore {
        ReadinessScore(
            id: UUID(),
            dayKey: dayKey,
            computedAt: Date(),
            score: 0,
            band: .moderate,
            summary: "Connect Apple Health to see your readiness score.",
            components: []
        )
    }

    /// Deterministic populated score for UI-test screenshot capture. Not used in production.
    static func uiTestMeasured(
        score: Int,
        dayKey: String,
        now: Date = Date(),
        summary: String? = nil
    ) -> ReadinessScore {
        let clamped = min(100, max(1, score))
        let band = ReadinessScoreCalculator.band(for: clamped)
        let resolvedSummary = summary?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return ReadinessScore(
            id: UUID(),
            dayKey: dayKey,
            computedAt: now,
            score: clamped,
            band: band,
            summary: resolvedSummary.isEmpty
                ? "\(band.displayTitle) (\(clamped)/100). \(band.coachingHint)"
                : resolvedSummary,
            components: [
                ReadinessComponent(
                    kind: .hrv,
                    score: 90,
                    weight: 0.35,
                    detail: "HRV 74 ms is near your 28-day baseline.",
                    isAvailable: true,
                    compactValue: "74 ms"
                ),
                ReadinessComponent(
                    kind: .sleep,
                    score: 88,
                    weight: 0.30,
                    detail: "You slept 7h 48m — solid recovery duration.",
                    isAvailable: true,
                    compactValue: "7h 48m"
                ),
                ReadinessComponent(
                    kind: .restingHeartRate,
                    score: 86,
                    weight: 0.20,
                    detail: "Resting HR 51 bpm is near your baseline.",
                    isAvailable: true,
                    compactValue: "51 bpm"
                ),
                ReadinessComponent(
                    kind: .trainingLoad,
                    score: 75,
                    weight: 0.15,
                    detail: "Normal training load.",
                    isAvailable: true
                )
            ]
        )
    }

    static var uiTestMeasuredInputs: ReadinessInputs {
        ReadinessInputs(
            hrvSDNNMs: 74,
            hrvBaselineMs: 72,
            restingHeartRateBpm: 51,
            restingHeartRateBaselineBpm: 52,
            sleepHours: 7.8,
            restorativeSleepFraction: 0.42,
            recentHardSets: 12,
            typicalHardSets72h: 12
        )
    }
}

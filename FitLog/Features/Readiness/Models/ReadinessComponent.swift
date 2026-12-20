//
//  ReadinessComponent.swift
//  FitLog
//

import Foundation

enum ReadinessComponentKind: String, Codable, CaseIterable, Sendable {
    case hrv
    case restingHeartRate
    case sleep
    case trainingLoad

    var displayTitle: String {
        switch self {
        case .hrv: return "HRV"
        case .restingHeartRate: return "Resting HR"
        case .sleep: return "Sleep"
        case .trainingLoad: return "Training load"
        }
    }

    var systemImage: String {
        switch self {
        case .hrv: return "waveform.path.ecg"
        case .restingHeartRate: return "heart.fill"
        case .sleep: return "bed.double.fill"
        case .trainingLoad: return "figure.strengthtraining.traditional"
        }
    }

    /// Extra "how this works" copy shown under the component in Readiness details.
    var methodologyExplanation: String? {
        switch self {
        case .trainingLoad:
            return "Hard sets are working, drop, failure, and AMRAP sets with logged reps from workouts you finished in the 72 hours before today. Warm-ups, timed holds, and cardio do not count. That total is compared with your typical 72-hour load from the 28 days before today. Well below typical is light; near typical is normal; well above typical is elevated or high."
        case .hrv, .restingHeartRate, .sleep:
            return nil
        }
    }
}

struct ReadinessComponent: Identifiable, Equatable, Sendable {
    let kind: ReadinessComponentKind
    let score: Double
    let weight: Double
    let detail: String
    let isAvailable: Bool
    /// Short measurement for the Today tiles, such as "74 ms" or "7h 48m".
    var compactValue: String? = nil

    var id: String { kind.rawValue }

    init(
        kind: ReadinessComponentKind,
        score: Double,
        weight: Double,
        detail: String,
        isAvailable: Bool,
        compactValue: String? = nil
    ) {
        self.kind = kind
        self.score = score
        self.weight = weight
        self.detail = detail
        self.isAvailable = isAvailable
        self.compactValue = compactValue
    }

    var weightedContribution: Double {
        guard isAvailable else { return 0 }
        return score * weight
    }

    /// Tile text. Prefers the value captured at scoring time, then a measurement still present in a cached detail string.
    var tileMeasurement: String? {
        if let compactValue, !compactValue.isEmpty { return compactValue }
        guard isAvailable else { return nil }
        return Self.measurement(in: detail, kind: kind)
    }

    private static func measurement(in detail: String, kind: ReadinessComponentKind) -> String? {
        let pattern: String
        switch kind {
        case .hrv: pattern = #"\d+ ms"#
        case .restingHeartRate: pattern = #"\d+ bpm"#
        case .sleep: pattern = #"\d+h(?: \d+m)?"#
        case .trainingLoad: return nil
        }
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(detail.startIndex..., in: detail)
        guard let match = regex.firstMatch(in: detail, range: range),
              let swiftRange = Range(match.range, in: detail) else { return nil }
        return String(detail[swiftRange])
    }
}

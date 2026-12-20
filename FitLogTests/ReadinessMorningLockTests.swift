//
//  ReadinessMorningLockTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct ReadinessMorningLockTests {
    @Test func nilStored_isReplaced() {
        let candidate = score(dayKey: "2026-06-28", value: 80, healthKinds: [.hrv])
        #expect(ReadinessMorningLock.shouldReplace(stored: nil, with: candidate))
    }

    @Test func placeholderStored_isReplaced() {
        let stored = ReadinessScore.placeholder(dayKey: "2026-06-28")
        let candidate = score(dayKey: "2026-06-28", value: 72, healthKinds: [])
        #expect(!stored.isMeasured)
        #expect(ReadinessMorningLock.shouldReplace(stored: stored, with: candidate))
    }

    @Test func equalCoverage_doesNotReplace() {
        let stored = score(dayKey: "2026-06-28", value: 87, healthKinds: [.hrv, .sleep, .restingHeartRate])
        let candidate = score(dayKey: "2026-06-28", value: 36, healthKinds: [.hrv, .sleep, .restingHeartRate])
        #expect(ReadinessMorningLock.healthCoverage(stored) == 3)
        #expect(ReadinessMorningLock.healthCoverage(candidate) == 3)
        #expect(!ReadinessMorningLock.shouldReplace(stored: stored, with: candidate))
    }

    @Test func lowerCoverage_doesNotReplace() {
        let stored = score(dayKey: "2026-06-28", value: 87, healthKinds: [.hrv, .sleep, .restingHeartRate])
        let candidate = score(dayKey: "2026-06-28", value: 55, healthKinds: [])
        #expect(!ReadinessMorningLock.shouldReplace(stored: stored, with: candidate))
    }

    @Test func richerCoverage_doesReplace() {
        let stored = score(dayKey: "2026-06-28", value: 70, healthKinds: [])
        let candidate = score(dayKey: "2026-06-28", value: 84, healthKinds: [.sleep])
        #expect(ReadinessMorningLock.shouldReplace(stored: stored, with: candidate))
    }

    @Test func differentDayKey_doesReplace() {
        let stored = score(dayKey: "2026-06-27", value: 80, healthKinds: [.hrv])
        let candidate = score(dayKey: "2026-06-28", value: 60, healthKinds: [])
        #expect(ReadinessMorningLock.shouldReplace(stored: stored, with: candidate))
    }

    private func score(dayKey: String, value: Int, healthKinds: [ReadinessComponentKind]) -> ReadinessScore {
        var components = healthKinds.map { kind in
            ReadinessComponent(kind: kind, score: Double(value), weight: 0.3, detail: kind.displayTitle, isAvailable: true)
        }
        components.append(
            ReadinessComponent(kind: .trainingLoad, score: 78, weight: 0.15, detail: "Normal training load", isAvailable: true)
        )
        return ReadinessScore(
            id: UUID(),
            dayKey: dayKey,
            computedAt: Date(),
            score: value,
            band: ReadinessScoreCalculator.band(for: value),
            summary: "Score \(value)",
            components: components
        )
    }
}

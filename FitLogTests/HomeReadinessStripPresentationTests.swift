//
//  HomeReadinessStripPresentationTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite struct HomeReadinessStripPresentationTests {
    @Test func unconnectedHealth_showsConnectPromptInsteadOfTrainingLoadScore() {
        let trainingLoadOnly = ReadinessScore(
            id: UUID(),
            dayKey: "2026-06-28",
            computedAt: Date(),
            score: 85,
            band: .optimal,
            summary: "Optimal readiness (85/100). Great recovery — a strong day for key lifts or PR attempts.",
            components: [
                ReadinessComponent(
                    kind: .trainingLoad,
                    score: 85,
                    weight: 0.15,
                    detail: "Normal training load.",
                    isAvailable: true
                )
            ]
        )

        let presentation = HomeReadinessStripPresentation.make(
            score: trainingLoadOnly,
            isLoading: false,
            healthConnectState: .connect
        )

        #expect(presentation.kind == .connectHealth)
        #expect(presentation.title == "Connect Apple Health")
        #expect(presentation.connectsHealthOnTap)
        #expect(!presentation.title.contains("85"))
        #expect(!presentation.accessibilityLabel.contains("Optimal readiness"))
    }

    @Test func connectedMeasuredScore_showsCompactReadyToPushRow() {
        let score = ReadinessScore.uiTestMeasured(score: 85, dayKey: "2026-06-28")
        let presentation = HomeReadinessStripPresentation.make(
            score: score,
            isLoading: false,
            healthConnectState: .hidden
        )

        #expect(presentation.kind == .measured(score: 85, status: "Ready to push"))
        #expect(presentation.title == "Readiness 85 · Ready to push")
        #expect(!presentation.connectsHealthOnTap)
        #expect(presentation.accessibilityLabel.contains("Readiness score 85 out of 100"))
        #expect(!presentation.title.contains("Optimal readiness"))
        #expect(!presentation.title.contains("/"))
    }

    @Test func uiTestFixtureScore_countsAsConnectedMeasuredReadiness() {
        let score = ReadinessScore.uiTestMeasured(score: 82, dayKey: "2026-12-21")
        #expect(score.hasHealthRecoveryMetrics)
        let presentation = HomeReadinessStripPresentation.make(
            score: score,
            isLoading: false,
            healthConnectState: .hidden
        )
        #expect(presentation.title == "Readiness 82 · Ready to push")
    }

    @Test func noHealthDataAfterConnectAttempt_keepsGuidanceReachableWithoutAskingToConnectAgain() {
        let presentation = HomeReadinessStripPresentation.make(
            score: ReadinessScore(
                id: UUID(),
                dayKey: "2026-06-28",
                computedAt: Date(),
                score: 58,
                band: .moderate,
                summary: "Moderate readiness based on training load.",
                components: []
            ),
            isLoading: false,
            healthConnectState: .noData
        )
        #expect(presentation.kind == .noRecoveryData)
        #expect(presentation.title == "No recovery data yet")
        #expect(presentation.connectsHealthOnTap)
        #expect(presentation.accessibilityHint.contains("Carbide sharing"))
    }

    @Test func compactStatus_mapsBandsWithoutShoutingLabels() {
        #expect(HomeReadinessStripPresentation.compactStatus(for: .optimal) == "Ready to push")
        #expect(HomeReadinessStripPresentation.compactStatus(for: .good) == "Ready")
        #expect(HomeReadinessStripPresentation.compactStatus(for: .moderate) == "Moderate")
        #expect(HomeReadinessStripPresentation.compactStatus(for: .low) == "Recover")
    }
}

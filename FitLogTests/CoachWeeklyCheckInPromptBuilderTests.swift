//
//  CoachWeeklyCheckInPromptBuilderTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct CoachWeeklyCheckInPromptBuilderTests {
    @Test func whyPrompt_isSanitizedAndNonMedical() {
        let card = ValidatedCoachActionCard(
            id: UUID(),
            schemaVersion: 1,
            title: "Ease Bench Press load for alex@example.com",
            detail: "Keep the session conservative.",
            payload: .applySessionAdjustment(
                ApplySessionAdjustmentPayload(
                    exerciseId: UUID(),
                    targetReps: 8,
                    reason: "Weekly check-in"
                )
            ),
            diff: CoachActionDiff(
                beforeSummary: "Bench Press 185 lb",
                afterSummary: "Bench Press 175 lb",
                compactPill: "Bench Press 185 lb → 175 lb"
            ),
            state: .ready,
            applyToTemplate: false
        )
        let proposal = CoachWeeklyCheckInProposal(
            id: card.id,
            kind: .readinessDeload,
            card: card,
            whyPrompt: "",
            targetDayKey: "2026-12-24"
        )
        let summary = CoachWeeklyCheckInSummary(
            weekKey: "2026-W52",
            reviewedWeekKey: "2026-W51",
            headline: "Weekly check-in",
            adherenceLine: "Adherence: 3 of 4 planned sessions.",
            prLine: "PRs: none logged last week.",
            volumeLine: "Volume: 8000 lb-reps last week.",
            readinessLine: "Readiness: averaged 42 last week.",
            limitationLine: "Limitations: Shoulder (avoid) note: 'MRI next week'",
            consistencyLockLine: nil,
            pauseAware: false
        )

        let prompt = CoachWeeklyCheckInPromptBuilder.whyPrompt(summary: summary, proposal: proposal)
        #expect(prompt.contains("@") == false)
        #expect(prompt.localizedCaseInsensitiveContains("email") == false)
        #expect(prompt.contains("MRI") == false)
        #expect(prompt.contains("not medical advice"))
        #expect(prompt.count <= CoachPromptCopySanitizer.maxPromptLength)
        assertNonMedical(prompt)
    }

    @Test func weekPrompt_stripsPersonalIdentifiersAndKeepsGuidanceFraming() {
        let summary = CoachWeeklyCheckInSummary(
            weekKey: "2026-W52",
            reviewedWeekKey: "2026-W51",
            headline: "Weekly check-in",
            adherenceLine: "Adherence: 2 sessions logged last week.",
            prLine: "PRs: 1 strength win.",
            volumeLine: "Volume: 6400 lb-reps last week.",
            readinessLine: nil,
            limitationLine: "coach@carbide.app",
            consistencyLockLine: "Consistency Lock is active (Travel). Streak stays frozen.",
            pauseAware: true
        )
        let prompt = CoachWeeklyCheckInPromptBuilder.weekPrompt(summary: summary)
        #expect(prompt.contains("@") == false)
        #expect(prompt.contains("Travel"))
        #expect(prompt.contains("not medical advice"))
        assertNonMedical(prompt)
    }

    private func assertNonMedical(_ prompt: String) {
        let banned = [
            "diagnos",
            "prescription",
            "doctor",
            "physical therapy",
            "rehab protocol",
            "cure",
            "injury treatment"
        ]
        let lowered = prompt.lowercased()
        for phrase in banned {
            #expect(!lowered.contains(phrase))
        }
    }
}

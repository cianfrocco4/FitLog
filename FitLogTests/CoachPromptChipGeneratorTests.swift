//
//  CoachPromptChipGeneratorTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct CoachPromptChipGeneratorTests {
    @Test func richState_returnsFourPrioritizedDistinctChips() {
        let chips = CoachPromptChipGenerator.chips(
            for: CoachPromptChipState(
                lastSessionName: "Push A",
                lastSessionDaysAgo: 1,
                readinessScore: 62,
                readinessBandTitle: "Moderate readiness",
                upcomingWorkoutName: "Pull A",
                isRestDay: false,
                limitationSummary: "Limitations: Shoulder (avoid)",
                sessionsThisWeek: 3,
                hasCompletedSessions: true
            )
        )

        #expect(chips.count == 4)
        #expect(Set(chips.map(\.id)).count == 4)
        #expect(Set(chips.map(\.title)).count == 4)
        #expect(Set(chips.map(\.prompt)).count == 4)
        #expect(chips.map(\.id) == ["last-session", "readiness", "upcoming", "limitations"])
        #expect(chips[0].prompt.contains("Push A"))
        #expect(chips[0].prompt.contains("yesterday"))
        #expect(chips[1].prompt.contains("62"))
        #expect(chips[2].prompt.contains("Pull A"))
        #expect(chips[3].prompt.contains("Shoulder"))
        assertSafeCoachCopy(chips.map(\.prompt) + chips.map(\.title))
    }

    @Test func emptyUser_alwaysReturnsFourValidDistinctChips() {
        let chips = CoachPromptChipGenerator.chips(for: .empty)

        #expect(chips.count == 4)
        #expect(Set(chips.map(\.id)).count == 4)
        #expect(Set(chips.map(\.title)).count == 4)
        #expect(Set(chips.map(\.prompt)).count == 4)
        #expect(chips.allSatisfy { !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        #expect(chips.allSatisfy { !$0.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        #expect(chips.contains(where: { $0.prompt.localizedCaseInsensitiveContains("first workout") }))
        assertSafeCoachCopy(chips.map(\.prompt) + chips.map(\.title))
    }

    @Test func restDayWithoutLimitation_stillReturnsFourChips() {
        let chips = CoachPromptChipGenerator.chips(
            for: CoachPromptChipState(
                lastSessionName: "Legs",
                lastSessionDaysAgo: 2,
                readinessScore: 80,
                readinessBandTitle: "Good readiness",
                upcomingWorkoutName: nil,
                isRestDay: true,
                limitationSummary: nil,
                sessionsThisWeek: 2,
                hasCompletedSessions: true
            )
        )

        #expect(chips.count == 4)
        #expect(chips.contains(where: { $0.id == "rest-day" }))
        #expect(Set(chips.map(\.prompt)).count == 4)
        assertSafeCoachCopy(chips.map(\.prompt))
    }

    @Test func emailLikeSessionName_fallsBackWithoutLeakingIdentifier() {
        let chips = CoachPromptChipGenerator.chips(
            for: CoachPromptChipState(
                lastSessionName: "alex@example.com",
                lastSessionDaysAgo: 0,
                readinessScore: nil,
                readinessBandTitle: nil,
                upcomingWorkoutName: "user@mail.test Push",
                isRestDay: false,
                limitationSummary: "Limitations: Knee (modify) note: 'call me at home'",
                sessionsThisWeek: 1,
                hasCompletedSessions: true
            )
        )

        #expect(chips.count == 4)
        let blob = chips.map(\.prompt).joined(separator: " ")
        #expect(!blob.contains("@"))
        #expect(!blob.localizedCaseInsensitiveContains("call me"))
        #expect(blob.contains("Knee"))
        assertSafeCoachCopy(chips.map(\.prompt))
    }

    @Test func partialState_fillsToFourChips() {
        let chips = CoachPromptChipGenerator.chips(
            for: CoachPromptChipState(
                lastSessionName: "Upper",
                lastSessionDaysAgo: 4,
                readinessScore: nil,
                readinessBandTitle: nil,
                upcomingWorkoutName: nil,
                isRestDay: false,
                limitationSummary: nil,
                sessionsThisWeek: 1,
                hasCompletedSessions: true
            )
        )

        #expect(chips.count == 4)
        #expect(chips.first?.id == "last-session")
        #expect(Set(chips.map(\.id)).count == 4)
    }
}

private func assertSafeCoachCopy(_ lines: [String]) {
    let banned = [
        "diagnos",
        "prescription",
        "doctor",
        "physical therapy",
        "rehab protocol",
        "cure",
        "injury treatment"
    ]
    for line in lines {
        let lowered = line.lowercased()
        #expect(!line.contains("@"))
        for term in banned {
            #expect(!lowered.contains(term), "Unexpected medical framing in: \(line)")
        }
    }
}

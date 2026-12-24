//
//  CoachAskCoachPayloadBuilderTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

@Suite
struct CoachAskCoachPayloadBuilderTests {
    @Test func workoutCompletion_prefillsSessionContextWithoutPIIOrMedicalCopy() {
        let payload = CoachAskCoachPayloadBuilder.workoutCompletion(
            workoutName: "Push A",
            personalRecordCount: 2
        )

        #expect(payload.source == .workoutCompletion)
        #expect(payload.prompt.contains("Push A"))
        #expect(payload.prompt.contains("2 PR"))
        #expect(payload.prompt.localizedCaseInsensitiveContains("general fitness guidance"))
        assertSafeAskCoachPrompt(payload.prompt)
    }

    @Test func workoutCompletion_stripsEmailLikeWorkoutNames() {
        let payload = CoachAskCoachPayloadBuilder.workoutCompletion(
            workoutName: "pat@example.com",
            personalRecordCount: 0
        )

        #expect(payload.prompt.contains("this workout"))
        #expect(!payload.prompt.contains("@"))
        assertSafeAskCoachPrompt(payload.prompt)
    }

    @Test func exerciseDetail_prefillsExerciseProgressPrompt() {
        let payload = CoachAskCoachPayloadBuilder.exerciseDetail(exerciseName: "Bench Press")

        #expect(payload.source == .exerciseDetail)
        #expect(payload.prompt.contains("Bench Press"))
        #expect(payload.prompt.localizedCaseInsensitiveContains("progressing"))
        assertSafeAskCoachPrompt(payload.prompt)
    }

    @Test func exerciseDetail_fallsBackWhenNameLooksLikeEmail() {
        let payload = CoachAskCoachPayloadBuilder.exerciseDetail(exerciseName: "coach@carbide.app")

        #expect(payload.prompt.contains("this exercise"))
        #expect(!payload.prompt.contains("@"))
        assertSafeAskCoachPrompt(payload.prompt)
    }

    @Test func homeOverflow_usesTodaysWorkoutWhenScheduled() {
        let payload = CoachAskCoachPayloadBuilder.homeOverflow(
            todayWorkoutName: "Pull A",
            isRestDay: false
        )

        #expect(payload.source == .homeOverflow)
        #expect(payload.prompt.contains("Pull A"))
        assertSafeAskCoachPrompt(payload.prompt)
    }

    @Test func homeOverflow_usesRestDayCopy() {
        let payload = CoachAskCoachPayloadBuilder.homeOverflow(
            todayWorkoutName: nil,
            isRestDay: true
        )

        #expect(payload.prompt.localizedCaseInsensitiveContains("rest day"))
        assertSafeAskCoachPrompt(payload.prompt)
    }

    @Test func homeOverflow_unscheduledFallbackStaysGeneric() {
        let payload = CoachAskCoachPayloadBuilder.homeOverflow(
            todayWorkoutName: "  ",
            isRestDay: false
        )

        #expect(payload.prompt.localizedCaseInsensitiveContains("what to train today"))
        assertSafeAskCoachPrompt(payload.prompt)
    }

    @Test func homeCatchUp_framesMissedSessionOnRestDay() {
        let payload = CoachAskCoachPayloadBuilder.homeCatchUp(
            missedWorkoutName: "Push A",
            isRestDay: true
        )

        #expect(payload.source == .homeOverflow)
        #expect(payload.prompt.contains("Push A"))
        #expect(payload.prompt.localizedCaseInsensitiveContains("missed"))
        #expect(payload.prompt.localizedCaseInsensitiveContains("catch-up"))
        #expect(payload.prompt.localizedCaseInsensitiveContains("rest and recovery"))
        #expect(!payload.prompt.localizedCaseInsensitiveContains("today's Push A"))
        #expect(!payload.prompt.localizedCaseInsensitiveContains("approach today's"))
        assertSafeAskCoachPrompt(payload.prompt)
    }

    @Test func homeCatchUp_framesMissedSessionOnUnscheduledDay() {
        let payload = CoachAskCoachPayloadBuilder.homeCatchUp(
            missedWorkoutName: "Pull A",
            isRestDay: false
        )

        #expect(payload.prompt.contains("Pull A"))
        #expect(payload.prompt.localizedCaseInsensitiveContains("catch-up"))
        #expect(payload.prompt.localizedCaseInsensitiveContains("unscheduled"))
        #expect(!payload.prompt.localizedCaseInsensitiveContains("today's Pull A"))
        assertSafeAskCoachPrompt(payload.prompt)
    }

    @Test func homeCatchUp_stripsEmailLikeWorkoutNames() {
        let payload = CoachAskCoachPayloadBuilder.homeCatchUp(
            missedWorkoutName: "alex@example.com",
            isRestDay: true
        )

        #expect(payload.prompt.contains("the missed workout"))
        #expect(!payload.prompt.contains("@"))
        assertSafeAskCoachPrompt(payload.prompt)
    }
}

private func assertSafeAskCoachPrompt(_ prompt: String) {
    #expect(!prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    #expect(prompt.count <= CoachPromptCopySanitizer.maxPromptLength)
    #expect(!prompt.contains("@"))

    let banned = [
        "diagnos",
        "prescription",
        "doctor",
        "physical therapy",
        "rehab protocol",
        "cure",
        "injury treatment",
        "ssn",
        "email"
    ]
    let lowered = prompt.lowercased()
    for term in banned {
        #expect(!lowered.contains(term), "Unexpected sensitive or medical copy in: \(prompt)")
    }
}

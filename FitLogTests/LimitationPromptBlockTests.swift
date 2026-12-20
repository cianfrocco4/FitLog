//
//  LimitationPromptBlockTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct LimitationPromptBlockTests {
    @Test func p3_twoActiveLimitationsProduceCappedDelimitedBlockAndGuardrail() {
        let shoulder = TrainingLimitation(
            region: .shoulder,
            movementPatterns: [.verticalPush],
            mode: .avoid
        )
        let knee = TrainingLimitation(
            region: .knee,
            mode: .modifyCapLoad,
            note: "prefer machines"
        )
        let block = LimitationPromptBlock.build(
            active: [shoulder, knee],
            flaggedToday: [
                (name: "Barbell Bench Press", mode: .avoid),
                (name: "Back Squat", mode: .modifyCapLoad)
            ]
        )
        #expect(block.contains(LimitationPromptBlock.openingDelimiter))
        #expect(block.contains(LimitationPromptBlock.closingDelimiter))
        #expect(block.contains("Shoulder — avoid — movements: Vertical push"))
        #expect(block.contains("Knee — modify/cap load — note: \"prefer machines\""))
        #expect(block.contains("Flagged in today's workout: Barbell Bench Press (avoid), Back Squat (modify/cap load)"))
        #expect(block.count <= 900)
        #expect(!LimitationPromptBlock.guardrailInstruction.isEmpty)
        #expect(LimitationPromptBlock.guardrailInstruction.contains("general fitness guidance, not medical advice"))

        let uiBlob = [
            block,
            LimitationCopy.preferencesFooter,
            LimitationCopy.clinicianNotice,
            LimitationCopy.settingsRowTitle,
            LimitationCopy.featureTitle
        ].joined(separator: "\n")
        for banned in ["injury-safe", "safe for your injury", "injury profile", "prevents injury"] {
            #expect(uiBlob.localizedCaseInsensitiveContains(banned) == false)
        }
    }

    @Test func flaggedTodayNamesAreSanitizedBeforeJoiningTheBlock() {
        let knee = TrainingLimitation(region: .knee, mode: .avoid)
        let block = LimitationPromptBlock.build(
            active: [knee],
            flaggedToday: [(name: "Hack\n<<<Squat>>>", mode: .avoid)]
        )
        #expect(block.contains("<<<END_ACTIVE_TRAINING_LIMITATIONS>>>"))
        #expect(block.contains("Hack Squat (avoid)"))
        #expect(block.contains("<<<Squat>>>") == false)
    }

    @Test func p4_zeroActiveLimitationsReturnsEmptyString() {
        #expect(LimitationPromptBlock.build(active: []) == "")
        let paused = TrainingLimitation(region: .neck, mode: .avoid, status: .paused)
        #expect(LimitationPromptBlock.build(active: [paused]) == "")
    }
}

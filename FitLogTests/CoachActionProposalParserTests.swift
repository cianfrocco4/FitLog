//
//  CoachActionProposalParserTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct CoachActionProposalParserTests {
    private let fromId = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
    private let toId = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!
    private let exerciseId = UUID(uuidString: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")!

    @Test func parsesSwapExerciseFromFencedJSON() {
        let raw = """
        Swap the overhead press.

        ```json
        {
          "schemaVersion": 1,
          "reply": "Swap the overhead press.",
          "actions": [
            {
              "kind": "swap_exercise",
              "title": "Swap OHP",
              "detail": "Shoulder-friendly accessory",
              "payload": {
                "targetScope": "active_session",
                "fromExerciseId": "\(fromId.uuidString)",
                "toExerciseId": "\(toId.uuidString)",
                "preservePrescription": true
              }
            }
          ]
        }
        ```
        """
        let parsed = CoachActionProposalParser.parse(raw)
        #expect(parsed.reply == "Swap the overhead press.")
        #expect(parsed.proposals.count == 1)
        #expect(parsed.rejections.isEmpty)
        guard case .swapExercise(let payload) = parsed.proposals[0].payload else {
            Issue.record("Expected swap_exercise payload")
            return
        }
        #expect(payload.targetScope == .activeSession)
        #expect(payload.fromExerciseId == fromId)
        #expect(payload.toExerciseId == toId)
        #expect(payload.preservePrescription == true)
        #expect(payload.applyToTemplate == false)
        #expect(parsed.proposals[0].applyToTemplate == false)
    }

    @Test func parsesAllMesocycleOperations() {
        let operations: [(String, String)] = [
            ("rename_focus", #""newFocusLabel": "Upper Strength""#),
            ("set_rest_day", ""),
            ("adjust_volume", #""volumeMultiplier": 0.8"#),
            ("swap_days", #""dayIndex": 3, "swapWithDayIndex": 5"#),
        ]
        for (operation, extra) in operations {
            let extraJSON = extra.isEmpty ? "" : ", \(extra)"
            let dayField = operation == "swap_days" ? "" : #""dayIndex": 4,"#
            let raw = """
            {"schemaVersion":1,"reply":"Edit Thursday.","actions":[{"kind":"edit_mesocycle_day","title":"Edit day","payload":{\(dayField)"operation":"\(operation)"\(extraJSON)}}]}
            """
            let parsed = CoachActionProposalParser.parse(raw)
            #expect(parsed.proposals.count == 1, "Expected \(operation) to parse")
            guard case .editMesocycleDay(let payload) = parsed.proposals.first?.payload else {
                Issue.record("Expected edit_mesocycle_day for \(operation)")
                continue
            }
            #expect(payload.operation.rawValue == operation)
            #expect(payload.applyToTemplate == false)
        }
    }

    @Test func parsesApplySessionAdjustment() {
        let raw = """
        {
          "schemaVersion": 1,
          "reply": "Drop the load slightly.",
          "actions": [
            {
              "kind": "apply_session_adjustment",
              "title": "Ease bench",
              "payload": {
                "exerciseId": "\(exerciseId.uuidString)",
                "targetWeightLb": 165,
                "targetReps": 8,
                "targetSets": 2,
                "targetRPE": 7.5,
                "reason": "Last set RPE ran high"
              }
            }
          ]
        }
        """
        let parsed = CoachActionProposalParser.parse(raw)
        #expect(parsed.reply == "Drop the load slightly.")
        #expect(parsed.proposals.count == 1)
        guard case .applySessionAdjustment(let payload) = parsed.proposals[0].payload else {
            Issue.record("Expected apply_session_adjustment")
            return
        }
        #expect(payload.exerciseId == exerciseId)
        #expect(payload.targetWeightLb == 165)
        #expect(payload.targetReps == 8)
        #expect(payload.targetSets == 2)
        #expect(payload.targetRPE == 7.5)
        #expect(payload.applyToTemplate == false)
        #expect(payload.reason == "Last set RPE ran high")
    }

    @Test func parsesLegacyNavigationKinds() {
        let kinds = ["openProgramBuilder", "openPlanTab", "openHomeTab"]
        for kind in kinds {
            let raw = """
            Advice first.
            ```json
            {"reply":"Open the right tab.","actions":[{"kind":"\(kind)","title":"Open","detail":"Go there"}]}
            ```
            """
            let parsed = CoachActionProposalParser.parse(raw)
            #expect(parsed.proposals.count == 1)
            guard case .navigation(let navigation) = parsed.proposals[0].payload else {
                Issue.record("Expected navigation for \(kind)")
                continue
            }
            #expect(navigation.rawValue == kind)
            #expect(parsed.proposals[0].applyToTemplate == false)
        }
    }

    @Test func applyToTemplateDefaultsFalseAndAcceptsSaveToTemplateAlias() {
        let omitted = """
        {"schemaVersion":1,"reply":"Adjust.","actions":[{"kind":"apply_session_adjustment","title":"Ease","payload":{"exerciseId":"\(exerciseId.uuidString)","targetSets":2,"reason":"Keep volume honest"}}]}
        """
        let omittedParsed = CoachActionProposalParser.parse(omitted)
        #expect(omittedParsed.proposals.first?.applyToTemplate == false)

        let alias = """
        {"schemaVersion":1,"reply":"Adjust.","actions":[{"kind":"apply_session_adjustment","title":"Ease","payload":{"exerciseId":"\(exerciseId.uuidString)","targetSets":2,"reason":"Keep volume honest","saveToTemplate":true}}]}
        """
        let aliasParsed = CoachActionProposalParser.parse(alias)
        #expect(aliasParsed.proposals.first?.applyToTemplate == true)

        let explicitWins = """
        {"schemaVersion":1,"reply":"Swap.","actions":[{"kind":"swap_exercise","title":"Swap","payload":{"targetScope":"today_workout","fromExerciseId":"\(fromId.uuidString)","toExerciseId":"\(toId.uuidString)","applyToTemplate":false,"saveToTemplate":true}}]}
        """
        let explicitParsed = CoachActionProposalParser.parse(explicitWins)
        #expect(explicitParsed.proposals.first?.applyToTemplate == false)
    }

    @Test func schemaVersion99DropsActionsAndKeepsReply() {
        let raw = """
        Future card.
        ```json
        {"schemaVersion":99,"reply":"Stay with the current plan.","actions":[{"kind":"openHomeTab","title":"Home"}]}
        ```
        """
        let parsed = CoachActionProposalParser.parse(raw)
        #expect(parsed.reply == "Stay with the current plan.")
        #expect(parsed.proposals.isEmpty)
        #expect(parsed.schemaVersion == 99)
        #expect(parsed.rejections.contains(where: { $0.reason == .unsupportedSchemaVersion }))
    }

    @Test func unknownKindIsDroppedWithoutFailingReply() {
        let raw = """
        {"schemaVersion":1,"reply":"Keep going.","actions":[{"kind":"delete_everything","title":"Nope"},{"kind":"openPlanTab","title":"Plan"}]}
        """
        let parsed = CoachActionProposalParser.parse(raw)
        #expect(parsed.reply == "Keep going.")
        #expect(parsed.proposals.count == 1)
        #expect(parsed.rejections.contains(where: { $0.reason == .unknownKind }))
        guard case .navigation(.openPlanTab) = parsed.proposals[0].payload else {
            Issue.record("Expected surviving navigation sibling")
            return
        }
    }

    @Test func truncatedAndMalformedJSONNeverCrash() {
        let truncated = """
        Hold the same load.

        ```json
        {"reply":"Hold the same load.","actions":[
        """
        let truncatedParsed = CoachActionProposalParser.parse(truncated)
        #expect(truncatedParsed.proposals.isEmpty)
        #expect(truncatedParsed.reply == "Hold the same load.")
        #expect(truncatedParsed.rejections.contains(where: { $0.reason == .truncatedJSON }))

        let malformed = #"{"reply":"Hi","actions":[{"kind":"openHomeTab""#
        let malformedParsed = CoachActionProposalParser.parse(malformed)
        #expect(malformedParsed.proposals.isEmpty)
        #expect(!malformedParsed.rejections.isEmpty)

        let plain = CoachActionProposalParser.parse("Just keep training consistently.")
        #expect(plain.reply == "Just keep training consistently.")
        #expect(plain.proposals.isEmpty)
    }

    @Test func partialValidAndInvalidActionsKeepSiblingAndReply() {
        let raw = """
        {
          "schemaVersion": 1,
          "reply": "Two ideas, one broken.",
          "actions": [
            { "kind": "swap_exercise", "title": "Broken swap", "payload": { "targetScope": "active_session" } },
            { "kind": "openHomeTab", "title": "Home", "detail": "See today" },
            { "kind": "apply_session_adjustment", "title": "Missing reason", "payload": { "exerciseId": "\(exerciseId.uuidString)", "targetSets": 3 } }
          ]
        }
        """
        let parsed = CoachActionProposalParser.parse(raw)
        #expect(parsed.reply == "Two ideas, one broken.")
        #expect(parsed.proposals.count == 1)
        #expect(parsed.rejections.count == 2)
        guard case .navigation(.openHomeTab) = parsed.proposals[0].payload else {
            Issue.record("Expected valid sibling to survive")
            return
        }
    }

    @Test func navigationPrefillIsPreserved() {
        let raw = """
        {"schemaVersion":1,"reply":"Build a split.","actions":[{"kind":"openProgramBuilder","title":"Open program builder","detail":"Start here","prefill":"Upper/Lower 4x"}]}
        """
        let parsed = CoachActionProposalParser.parse(raw)
        #expect(parsed.proposals.count == 1)
        #expect(parsed.proposals[0].prefill == "Upper/Lower 4x")
        guard case .navigation(.openProgramBuilder) = parsed.proposals[0].payload else {
            Issue.record("Expected openProgramBuilder navigation")
            return
        }
    }

    @Test func nullOptionalFieldsAreTreatedAsOmitted() {
        let raw = """
        {"schemaVersion":1,"reply":"Ease the set.","actions":[{"kind":"apply_session_adjustment","title":"Ease","payload":{"exerciseId":"\(exerciseId.uuidString)","targetWeightLb":165,"targetReps":null,"targetSets":2,"targetRPE":null,"reason":"Last set ran hot"}}]}
        """
        let parsed = CoachActionProposalParser.parse(raw)
        #expect(parsed.rejections.isEmpty)
        #expect(parsed.proposals.count == 1)
        guard case .applySessionAdjustment(let payload) = parsed.proposals[0].payload else {
            Issue.record("Expected adjustment with null optionals omitted")
            return
        }
        #expect(payload.targetWeightLb == 165)
        #expect(payload.targetReps == nil)
        #expect(payload.targetSets == 2)
        #expect(payload.targetRPE == nil)
    }

    @Test func jsonBooleansAreNotDecodedAsNumbers() {
        let raw = """
        {"schemaVersion":1,"reply":"Edit Monday.","actions":[{"kind":"edit_mesocycle_day","title":"Edit","payload":{"dayIndex":true,"operation":"set_rest_day"}}]}
        """
        let parsed = CoachActionProposalParser.parse(raw)
        #expect(parsed.proposals.isEmpty)
        #expect(parsed.rejections.contains(where: { $0.reason == .invalidField }))
    }

    @Test func trailingJSONObjectWithoutFenceStillParses() {
        let raw = """
        Use the plan tab.
        {"schemaVersion":1,"reply":"Use the plan tab.","actions":[{"kind":"openPlanTab","title":"Plan"}]}
        """
        let parsed = CoachActionProposalParser.parse(raw)
        #expect(parsed.reply == "Use the plan tab.")
        #expect(parsed.proposals.count == 1)
    }
}

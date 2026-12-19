//
//  CoachChatActionCardPromptTests.swift
//  FitLogTests
//
//  Prompt-side coverage for the Coach schema v1 action-card suffix.
//

import Foundation
import Testing
@testable import FitLog

struct CoachChatActionCardPromptTests {
    private let ohpId = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    private let lateralId = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
    private let benchId = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!

    @Test func structuredSuffixIncludesSchemaV1Contract() {
        let suffix = AIService.coachChatStructuredSuffix

        #expect(suffix.contains("schemaVersion"))
        #expect(suffix.contains("schemaVersion MUST be 1") || suffix.contains("\"schemaVersion\": 1"))
        #expect(suffix.contains("\"reply\""))
        #expect(suffix.contains("\"actions\""))
        #expect(suffix.contains("kind"))
        #expect(suffix.contains("title"))
        #expect(suffix.contains("payload"))

        #expect(suffix.contains("swap_exercise"))
        #expect(suffix.contains("edit_mesocycle_day"))
        #expect(suffix.contains("apply_session_adjustment"))
        #expect(suffix.contains("openProgramBuilder"))
        #expect(suffix.contains("openPlanTab"))
        #expect(suffix.contains("openHomeTab"))

        #expect(suffix.contains("prefill"))
        #expect(suffix.contains("Preserve prefill") || suffix.contains("preserve prefill"))
        #expect(suffix.contains("applyToTemplate defaults to false") || suffix.contains("\"applyToTemplate\": false"))
        #expect(suffix.contains("```json"))

        #expect(suffix.contains("targetScope"))
        #expect(suffix.contains("fromExerciseId"))
        #expect(suffix.contains("toExerciseId"))
        #expect(suffix.contains("programDayKey"))
        #expect(suffix.contains("operation"))
        #expect(suffix.contains("dayKey"))
        #expect(suffix.contains("dayIndex"))
        #expect(suffix.contains("newFocusLabel"))
        #expect(suffix.contains("volumeMultiplier"))
        #expect(suffix.contains("setDelta"))
        #expect(suffix.contains("swapWithDayIndex"))
        #expect(suffix.contains("exerciseId"))
        #expect(suffix.contains("reason"))
        #expect(suffix.contains("targetWeightLb"))
        #expect(suffix.contains("targetReps"))
        #expect(suffix.contains("targetSets"))
        #expect(suffix.contains("targetRPE"))
    }

    @Test func structuredSuffixIncludesExactValidatorBounds() {
        let suffix = AIService.coachChatStructuredSuffix

        #expect(suffix.contains("1...10"))
        #expect(suffix.contains("1...16"))
        #expect(suffix.contains("yyyy-MM-dd"))
        #expect(suffix.contains("0...6"))
        #expect(suffix.contains("1...48"))
        #expect(suffix.contains("-3...2"))
        #expect(suffix.contains("0.5...1.25"))
        #expect(suffix.contains("1...50"))
        #expect(suffix.contains("5.0...10.0"))
        #expect(suffix.contains("1500"))
        #expect(suffix.contains("25%"))
        #expect(suffix.contains("50 lb"))
        #expect(suffix.contains("40%"))
        #expect(suffix.contains("active_session"))
        #expect(suffix.contains("today_workout"))
        #expect(suffix.contains("program_day"))
        #expect(suffix.contains("rename_focus"))
        #expect(suffix.contains("set_rest_day"))
        #expect(suffix.contains("adjust_volume"))
        #expect(suffix.contains("swap_days"))
    }

    @Test func structuredSuffixIncludesGroundedNonMedicalRules() {
        let suffix = AIService.coachChatStructuredSuffix
        let prompt = AIService.fitLogCoachSystemPrompt + suffix

        #expect(suffix.contains("Never invent UUIDs") || suffix.contains("never invent UUIDs"))
        #expect(suffix.contains("omit that mutating action") || suffix.contains("omit the mutating"))
        #expect(suffix.contains("Never auto-apply") || suffix.contains("never auto-apply"))
        #expect(prompt.contains("not medical advice") || prompt.contains("This is not medical advice"))
        #expect(suffix.contains("qualified clinician"))
        #expect(suffix.contains("pain, injury, surgery, pregnancy, or cardiac"))
        #expect(suffix.contains("conservative programming"))
    }

    @Test func structuredSuffixExamplePayloadsParseAndValidate() {
        let fences = jsonFences(in: AIService.coachChatStructuredSuffix)
        #expect(!fences.isEmpty)

        var sawSwap = false
        var sawAdjustment = false
        var sawMesocycle = false
        var sawNavigationPrefill = false
        let context = readyContext()

        for fence in fences {
            let raw = """
            Coaching reply.

            ```json
            \(fence)
            ```
            """
            let parsed = CoachActionProposalParser.parse(raw)
            #expect(parsed.rejections.isEmpty, "Prompt example JSON must parse cleanly: \(parsed.rejections)")
            #expect(!parsed.reply.isEmpty)
            #expect(parsed.schemaVersion == 1)
            #expect(!parsed.proposals.isEmpty)

            for proposal in parsed.proposals {
                #expect(proposal.schemaVersion == 1)
                #expect(proposal.applyToTemplate == false)
                #expect(!proposal.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                switch proposal.payload {
                case .swapExercise(let payload):
                    sawSwap = true
                    #expect(payload.applyToTemplate == false)
                    #expect(payload.fromExerciseId == ohpId)
                    #expect(payload.toExerciseId == lateralId)
                case .applySessionAdjustment(let payload):
                    sawAdjustment = true
                    #expect(payload.applyToTemplate == false)
                    #expect(payload.exerciseId == benchId)
                    #expect(payload.reason.contains("\n") == false)
                case .editMesocycleDay(let payload):
                    sawMesocycle = true
                    #expect(payload.applyToTemplate == false)
                    #expect(payload.dayIndex == 4 || payload.dayKey == "2026-12-17")
                case .navigation(let kind):
                    #expect(kind == .openProgramBuilder || kind == .openPlanTab || kind == .openHomeTab)
                    if kind == .openProgramBuilder {
                        sawNavigationPrefill = proposal.prefill == "Upper/Lower 4x"
                    }
                }

                switch CoachActionValidator.validate(proposal, context: context) {
                case .accepted(let card):
                    #expect(card.state == .ready)
                    #expect(card.applyToTemplate == false)
                    #expect(card.schemaVersion == 1)
                    if case .navigation = card.payload {
                        #expect(card.prefill == proposal.prefill)
                    } else {
                        #expect(card.diff != nil)
                    }
                case .rejected(let rejection):
                    Issue.record("Prompt example failed validation: \(rejection.reason) \(rejection.message)")
                }
            }
        }

        #expect(sawSwap)
        #expect(sawAdjustment)
        #expect(sawMesocycle)
        #expect(sawNavigationPrefill)
    }

    @Test func structuredSuffixKeepsLegacyNavigationPrefillShape() {
        let suffix = AIService.coachChatStructuredSuffix
        #expect(suffix.contains("{ \"kind\": \"openProgramBuilder\", \"title\": \"Open program builder\", \"detail\": \"optional one-line reason\", \"prefill\": \"optional notes to prefill\" }"))

        let raw = """
        Build a split.

        ```json
        {
          "schemaVersion": 1,
          "reply": "Build a split.",
          "actions": [
            { "kind": "openProgramBuilder", "title": "Open program builder", "detail": "Start here", "prefill": "Upper/Lower 4x" }
          ]
        }
        ```
        """
        let parsed = CoachActionProposalParser.parse(raw)
        #expect(parsed.rejections.isEmpty)
        #expect(parsed.proposals.count == 1)
        #expect(parsed.proposals[0].prefill == "Upper/Lower 4x")
        guard case .navigation(.openProgramBuilder) = parsed.proposals[0].payload else {
            Issue.record("Expected openProgramBuilder navigation")
            return
        }
        guard case .accepted(let card) = CoachActionValidator.validate(parsed.proposals[0], context: readyContext()) else {
            Issue.record("Navigation example should validate")
            return
        }
        #expect(card.prefill == "Upper/Lower 4x")
        #expect(card.applyToTemplate == false)
    }

    // MARK: - Fixtures

    private func jsonFences(in text: String) -> [String] {
        var fences: [String] = []
        var searchStart = text.startIndex
        while let start = text.range(of: "```json", range: searchStart..<text.endIndex) {
            guard let end = text.range(of: "```", range: start.upperBound..<text.endIndex) else { break }
            let slice = String(text[start.upperBound..<end.lowerBound])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if slice.hasPrefix("{") {
                fences.append(slice)
            }
            searchStart = end.upperBound
        }
        return fences
    }

    private func readyContext() -> CoachActionValidationContext {
        let ohp = Exercise(id: ohpId, name: "Barbell OHP", description: "", targetedMuscles: [.frontDelts])
        let lateral = Exercise(id: lateralId, name: "Seated DB Lateral Raise", description: "", targetedMuscles: [.sideDelts])
        let bench = Exercise(id: benchId, name: "Bench Press", description: "", targetedMuscles: [.chest])
        return CoachActionValidationContext(
            exercisesById: [ohpId: ohp, lateralId: lateral, benchId: bench],
            activeSessionExercises: [
                CoachActionExerciseSnapshot(
                    exerciseId: ohpId,
                    name: "Barbell OHP",
                    workingWeightLb: 95,
                    reps: 10,
                    sets: 3,
                    recommendedReps: "10–12"
                ),
                CoachActionExerciseSnapshot(
                    exerciseId: benchId,
                    name: "Bench Press",
                    workingWeightLb: 185,
                    reps: 8,
                    sets: 3,
                    recommendedReps: "8"
                ),
            ],
            todayWorkoutExercises: nil,
            mesocycleDays: [
                CoachActionMesocycleDaySnapshot(dayIndex: 1, dayName: "Mon", focusLabel: "Push"),
                CoachActionMesocycleDaySnapshot(dayIndex: 4, dayKey: "2026-12-17", dayName: "Thu", focusLabel: "Legs"),
                CoachActionMesocycleDaySnapshot(dayIndex: 5, dayName: "Fri", focusLabel: "Pull"),
            ],
            displayUnit: .pounds
        )
    }
}

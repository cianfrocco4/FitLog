//
//  InjuryLimitationGenerationGuardrailTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct InjuryLimitationGenerationGuardrailTests {
    @Test func localProposalSubstitutesAvoidedShoulderPress() {
        let library = StrengthExerciseSeed.allExercises()
        var input = DynamicProgramGenerationRequest.simpleDefault().splitInput
        input.sessionsPerWeek = 3
        input.splitPreference = "Push / Pull / Legs"
        let proposal = DynamicProgramMapper.localWorkoutSplitProposal(from: input, library: library)
        let filtered = InjuryLimitationGuardrailEngine.apply(
            to: proposal,
            library: library,
            limitations: [InjuryLimitation(region: .shoulder, severity: .avoid)]
        )

        let limitations = [InjuryLimitation(region: .shoulder, severity: .avoid)]
        var substitutedCount = 0
        for (originalDay, filteredDay) in zip(proposal.workouts, filtered.workouts) {
            for (originalSlot, filteredSlot) in zip(originalDay.slots, filteredDay.slots) {
                guard let originalName = originalSlot.suggestedExerciseName,
                      let originalExercise = library.first(where: { $0.name == originalName }) else {
                    continue
                }
                let originalDecision = InjuryLimitationGuardrailEngine.evaluate(
                    exercise: originalExercise,
                    library: library,
                    limitations: limitations
                )
                guard case .avoid = originalDecision else { continue }

                let swap = InjuryLimitationGuardrailEngine.suggestedSubstitution(
                    for: originalExercise,
                    library: library,
                    limitations: limitations
                )
                if let swap {
                    #expect(filteredSlot.suggestedExerciseName == swap.name)
                    substitutedCount += 1
                    let swapDecision = InjuryLimitationGuardrailEngine.evaluate(
                        exercise: swap,
                        library: library,
                        limitations: limitations
                    )
                    if case .avoid = swapDecision {
                        Issue.record("Swap \(swap.name) still matches the shoulder avoid rule")
                    }
                } else {
                    #expect(filteredSlot.suggestedExerciseName == originalName)
                }
            }
        }
        #expect(substitutedCount > 0)
    }

    @Test func generatedProgramAvoidsKneeSquatWhenSeverityIsAvoid() {
        let library = StrengthExerciseSeed.allExercises()
        let squat = library.first { $0.name == "Back Squat (High Bar)" }!
        let program = DynamicProgram(
            name: "Knee Guardrail",
            blocks: [
                ProgramBlock(
                    name: "Block 1",
                    focus: BlockFocus(kind: .strength),
                    durationWeeks: 4,
                    weeklyTemplates: [
                        BlockWeeklyTemplate(
                            dayName: "Legs",
                            focus: "Lower",
                            slots: [
                                SplitBuilderEditableSlot(
                                    label: "Squat",
                                    targetMuscleNames: ["Quads"],
                                    sets: 3,
                                    reps: "5",
                                    suggestedExerciseName: squat.name,
                                    suggestedExerciseOverrideId: squat.id
                                )
                            ]
                        )
                    ],
                    progressionStrategy: .doubleProgression,
                    isDeloadBlock: false,
                    volumeMultiplier: 1
                )
            ],
            defaultSessionsPerWeek: 3
        )

        let filtered = InjuryLimitationGuardrailEngine.apply(
            to: program,
            library: library,
            limitations: [InjuryLimitation(region: .knee, severity: .avoid)]
        )
        let name = filtered.blocks[0].weeklyTemplates[0].slots[0].suggestedExerciseName
        #expect(name != squat.name)
        if let name, let exercise = library.first(where: { $0.name == name }) {
            let decision = InjuryLimitationGuardrailEngine.evaluate(
                exercise: exercise,
                library: library,
                limitations: [InjuryLimitation(region: .knee, severity: .avoid)]
            )
            if case .avoid = decision {
                Issue.record("Program swap \(name) still matches the knee avoid rule")
            }
        }
    }

    @Test func modifyKneeKeepsSquatAndCoachPromptStaysConcise() {
        let library = StrengthExerciseSeed.allExercises()
        let squat = library.first { $0.name == "Back Squat (High Bar)" }!
        let program = DynamicProgram(
            name: "Modify Guardrail",
            blocks: [
                ProgramBlock(
                    name: "Block 1",
                    focus: BlockFocus(kind: .general),
                    durationWeeks: 4,
                    weeklyTemplates: [
                        BlockWeeklyTemplate(
                            dayName: "Legs",
                            focus: "Lower",
                            slots: [
                                SplitBuilderEditableSlot(
                                    label: "Squat",
                                    targetMuscleNames: ["Quads"],
                                    sets: 3,
                                    reps: "8-12",
                                    suggestedExerciseName: squat.name
                                )
                            ]
                        )
                    ],
                    progressionStrategy: .doubleProgression,
                    isDeloadBlock: false,
                    volumeMultiplier: 1
                )
            ],
            defaultSessionsPerWeek: 3
        )
        let limitations = [InjuryLimitation(region: .knee, severity: .modifyLighten, note: "controlled depth")]
        let filtered = InjuryLimitationGuardrailEngine.apply(
            to: program,
            library: library,
            limitations: limitations
        )
        #expect(filtered.blocks[0].weeklyTemplates[0].slots[0].suggestedExerciseName == squat.name)

        let prompt = InjuryLimitationGuardrailEngine.promptAddendum(limitations: limitations)
        #expect(prompt.contains("Knee: Modify / Lighten"))
        #expect(prompt.contains("controlled depth"))
        #expect(prompt.count <= InjuryLimitationGuardrailEngine.maxPromptCharacters)

        let existing = LimitationPromptBlock.build(
            active: InjuryLimitationGuardrailEngine.trainingLimitations(from: limitations)
        )
        #expect(existing.count <= LimitationPromptBlock.maxCharacters)
        #expect(existing.contains("Knee"))
    }

    @Test func inactiveProfileDoesNotChangeGeneratedProgram() {
        let library = StrengthExerciseSeed.allExercises()
        let press = library.first { $0.name == "Overhead Barbell Press" }!
        let program = DynamicProgram(
            name: "Inactive",
            blocks: [
                ProgramBlock(
                    name: "Block 1",
                    focus: BlockFocus(kind: .hypertrophy),
                    durationWeeks: 4,
                    weeklyTemplates: [
                        BlockWeeklyTemplate(
                            dayName: "Push",
                            focus: "Push",
                            slots: [
                                SplitBuilderEditableSlot(
                                    label: "Press",
                                    targetMuscleNames: ["Shoulders"],
                                    sets: 3,
                                    reps: "8-12",
                                    suggestedExerciseName: press.name
                                )
                            ]
                        )
                    ],
                    progressionStrategy: .doubleProgression,
                    isDeloadBlock: false,
                    volumeMultiplier: 1
                )
            ],
            defaultSessionsPerWeek: 3
        )
        let filtered = InjuryLimitationGuardrailEngine.apply(
            to: program,
            library: library,
            limitations: [InjuryLimitation(region: .shoulder, severity: .avoid, isActive: false)]
        )
        #expect(filtered.blocks[0].weeklyTemplates[0].slots[0].suggestedExerciseName == press.name)
    }
}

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
        let limitations = [TrainingLimitation(region: .shoulder, mode: .avoid)]
        let filtered = InjuryLimitationGuardrailEngine.apply(
            to: proposal,
            library: library,
            trainingLimitations: limitations
        )
        let originalAvoid = proposal.workouts.flatMap(\.slots).compactMap(\.suggestedExerciseName).filter { name in
            guard let exercise = library.first(where: { $0.name == name }) else { return false }
            if case .avoid = InjuryLimitationGuardrailEngine.evaluate(
                exercise: exercise,
                library: library,
                trainingLimitations: limitations
            ) {
                return true
            }
            return false
        }
        #expect(!originalAvoid.isEmpty)

        let remaining = filtered.workouts.flatMap(\.slots).compactMap(\.suggestedExerciseName)
        for name in remaining {
            guard let exercise = library.first(where: { $0.name == name }) else { continue }
            if case .avoid = InjuryLimitationGuardrailEngine.evaluate(
                exercise: exercise,
                library: library,
                trainingLimitations: limitations
            ) {
                Issue.record("Local proposal still includes Avoid exercise \(name)")
            }
        }
        #expect(originalAvoid.contains { remaining.contains($0) } == false)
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
        let names = filtered.blocks[0].weeklyTemplates[0].slots.compactMap(\.suggestedExerciseName)
        #expect(!names.contains(squat.name))
        for name in names {
            guard let exercise = library.first(where: { $0.name == name }) else { continue }
            let decision = InjuryLimitationGuardrailEngine.evaluate(
                exercise: exercise,
                library: library,
                limitations: [InjuryLimitation(region: .knee, severity: .avoid)]
            )
            if case .avoid = decision {
                Issue.record("Program still contains knee Avoid exercise \(name)")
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

    @Test func otherExcludedAvoidNeverRemainsWhenNoSubstituteExists() {
        let only = Exercise(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!,
            name: "Custom Avoid Lift",
            description: "",
            targetedMuscles: [.other]
        )
        let program = DynamicProgram(
            name: "Other Avoid",
            blocks: [
                ProgramBlock(
                    name: "Block 1",
                    focus: BlockFocus(kind: .general),
                    durationWeeks: 4,
                    weeklyTemplates: [
                        BlockWeeklyTemplate(
                            dayName: "Day 1",
                            focus: "Full",
                            slots: [
                                SplitBuilderEditableSlot(
                                    label: "Custom",
                                    targetMuscleNames: ["Other"],
                                    sets: 3,
                                    reps: "8-12",
                                    suggestedExerciseName: only.name,
                                    suggestedExerciseOverrideId: only.id
                                ),
                                SplitBuilderEditableSlot(
                                    label: "Keep",
                                    targetMuscleNames: ["Other"],
                                    sets: 3,
                                    reps: "8-12",
                                    suggestedExerciseName: "Safe Keep Lift"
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
        let limitation = TrainingLimitation(
            region: .other,
            mode: .avoid,
            excludedExerciseIDs: [only.id],
            excludedExerciseNames: [only.name]
        )
        let filtered = InjuryLimitationGuardrailEngine.apply(
            to: program,
            library: [only],
            trainingLimitations: [limitation]
        )
        let names = filtered.blocks[0].weeklyTemplates[0].slots.compactMap(\.suggestedExerciseName)
        #expect(!names.contains(only.name))
        #expect(names == ["Safe Keep Lift"])
        let warnings = InjuryLimitationGuardrailEngine.removalWarnings(from: filtered)
        #expect(warnings.contains { $0.contains(only.name) })
        #expect(filtered.blocks[0].weeklyTemplates[0].dayNotes?.contains(InjuryLimitationCopy.removedAvoidPrefix) == true)
    }

    @Test func generatedProgramNeverKeepsAvoidFlaggedExercises() {
        let library = StrengthExerciseSeed.allExercises()
        let squat = library.first { $0.name == "Back Squat (High Bar)" }!
        let program = DynamicProgram(
            name: "Never Keep Avoid",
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
        let limitation = TrainingLimitation(
            region: .other,
            mode: .avoid,
            excludedExerciseIDs: [squat.id],
            excludedExerciseNames: [squat.name]
        )
        let filtered = InjuryLimitationGuardrailEngine.apply(
            to: program,
            library: library,
            trainingLimitations: [limitation]
        )
        for slot in filtered.blocks[0].weeklyTemplates[0].slots {
            guard let name = slot.suggestedExerciseName,
                  let exercise = InjuryLimitationGuardrailEngine.resolveExercise(
                    named: name,
                    overrideId: slot.suggestedExerciseOverrideId,
                    library: library
                  ) else { continue }
            let decision = InjuryLimitationGuardrailEngine.evaluate(
                exercise: exercise,
                library: library,
                trainingLimitations: [limitation]
            )
            if case .avoid = decision {
                Issue.record("Generated program still contains Avoid exercise \(name)")
            }
        }
        #expect(
            filtered.blocks[0].weeklyTemplates[0].slots.contains {
                $0.suggestedExerciseName == squat.name
            } == false
        )
    }

    @Test func savedProfileApplyUsesFullTrainingLimitationExclusions() throws {
        let suite = "fitlog.tests.injuryLimitations.saved.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let squat = StrengthExerciseSeed.allExercises().first { $0.name == "Back Squat (High Bar)" }!
        let store = UserDefaultsLimitationStore(defaults: defaults)
        try store.save([
            TrainingLimitation(
                region: .other,
                mode: .avoid,
                excludedExerciseIDs: [squat.id],
                excludedExerciseNames: [squat.name]
            )
        ])

        let program = DynamicProgram(
            name: "Saved exclusions",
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

        let filtered = InjuryLimitationGuardrailEngine.applyUsingSavedProfile(
            to: program,
            library: [squat],
            store: store
        )
        #expect(filtered.blocks[0].weeklyTemplates[0].slots.isEmpty)
        #expect(
            InjuryLimitationGuardrailEngine.removalWarnings(from: filtered).contains {
                $0.contains(squat.name)
            }
        )
    }

    @Test func repeatedGuardrailPassDoesNotDuplicateRemovalNotes() {
        let only = Exercise(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!,
            name: "Custom Avoid Lift",
            description: "",
            targetedMuscles: [.other]
        )
        let program = DynamicProgram(
            name: "Repeat notes",
            blocks: [
                ProgramBlock(
                    name: "Block 1",
                    focus: BlockFocus(kind: .general),
                    durationWeeks: 4,
                    weeklyTemplates: [
                        BlockWeeklyTemplate(
                            dayName: "Day 1",
                            focus: "Full",
                            slots: [
                                SplitBuilderEditableSlot(
                                    label: "Custom",
                                    targetMuscleNames: ["Other"],
                                    sets: 3,
                                    reps: "8-12",
                                    suggestedExerciseName: only.name,
                                    suggestedExerciseOverrideId: only.id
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
        let limitation = TrainingLimitation(
            region: .other,
            mode: .avoid,
            excludedExerciseIDs: [only.id],
            excludedExerciseNames: [only.name]
        )
        let once = InjuryLimitationGuardrailEngine.apply(
            to: program,
            library: [only],
            trainingLimitations: [limitation]
        )
        var restored = once
        restored.blocks[0].weeklyTemplates[0].slots = program.blocks[0].weeklyTemplates[0].slots
        let twice = InjuryLimitationGuardrailEngine.apply(
            to: restored,
            library: [only],
            trainingLimitations: [limitation]
        )
        let warnings = InjuryLimitationGuardrailEngine.removalWarnings(from: twice)
        #expect(warnings.count == 1)
        #expect(twice.blocks[0].weeklyTemplates[0].slots.isEmpty)
    }

    @Test func removingAvoidSlotsRefillsThinDaysWithSafeExercises() {
        let avoided = Exercise(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-FFFFFFFFFFFF")!,
            name: "Custom Avoid Lift",
            description: "",
            targetedMuscles: [.other]
        )
        let safe = Array(StrengthExerciseSeed.allExercises().prefix(4))
        let library = [avoided] + safe
        let program = DynamicProgram(
            name: "Thin refill",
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
                                    label: "Custom",
                                    targetMuscleNames: ["Other"],
                                    sets: 3,
                                    reps: "8-12",
                                    suggestedExerciseName: avoided.name,
                                    suggestedExerciseOverrideId: avoided.id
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
        let limitation = TrainingLimitation(
            region: .other,
            mode: .avoid,
            excludedExerciseIDs: [avoided.id],
            excludedExerciseNames: [avoided.name]
        )
        let filtered = InjuryLimitationGuardrailEngine.apply(
            to: program,
            library: library,
            trainingLimitations: [limitation]
        )
        let slots = filtered.blocks[0].weeklyTemplates[0].slots
        #expect(slots.count >= 3)
        #expect(!slots.contains { $0.suggestedExerciseName == avoided.name })
        for slot in slots {
            guard let name = slot.suggestedExerciseName,
                  let exercise = InjuryLimitationGuardrailEngine.resolveExercise(
                    named: name,
                    overrideId: slot.suggestedExerciseOverrideId,
                    library: library
                  ) else { continue }
            if case .avoid = InjuryLimitationGuardrailEngine.evaluate(
                exercise: exercise,
                library: library,
                trainingLimitations: [limitation]
            ) {
                Issue.record("Refill left Avoid exercise \(name)")
            }
        }

        var restored = filtered
        restored.blocks[0].weeklyTemplates[0].slots.append(
            SplitBuilderEditableSlot(
                label: "Custom",
                targetMuscleNames: ["Other"],
                sets: 3,
                reps: "8-12",
                suggestedExerciseName: avoided.name,
                suggestedExerciseOverrideId: avoided.id
            )
        )
        let secondPass = InjuryLimitationGuardrailEngine.apply(
            to: restored,
            library: library,
            trainingLimitations: [limitation]
        )
        let secondSlots = secondPass.blocks[0].weeklyTemplates[0].slots
        #expect(secondSlots.count >= 3)
        #expect(!secondSlots.contains { $0.suggestedExerciseName == avoided.name })
        #expect(InjuryLimitationGuardrailEngine.removalWarnings(from: secondPass).count == 1)
    }

    @Test func finisherOnlyRemainderStillRefillsSafeStrengthSlots() {
        let avoided = Exercise(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-111111111111")!,
            name: "Custom Avoid Lift",
            description: "",
            targetedMuscles: [.other]
        )
        let safe = Array(StrengthExerciseSeed.allExercises().prefix(4))
        let library = [avoided] + safe
        let program = DynamicProgram(
            name: "Finisher refill",
            blocks: [
                ProgramBlock(
                    name: "Block 1",
                    focus: BlockFocus(kind: .strength),
                    durationWeeks: 4,
                    weeklyTemplates: [
                        BlockWeeklyTemplate(
                            dayName: "Push",
                            focus: "Push",
                            slots: [
                                SplitBuilderEditableSlot(
                                    label: "Custom",
                                    targetMuscleNames: ["Other"],
                                    sets: 3,
                                    reps: "8-12",
                                    suggestedExerciseName: avoided.name,
                                    suggestedExerciseOverrideId: avoided.id
                                ),
                                SplitBuilderEditableSlot(
                                    label: "Finisher",
                                    targetMuscleNames: [],
                                    sets: 1,
                                    reps: "10 min",
                                    suggestedExerciseName: "Bike",
                                    modality: .cardio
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
        let limitation = TrainingLimitation(
            region: .other,
            mode: .avoid,
            excludedExerciseIDs: [avoided.id],
            excludedExerciseNames: [avoided.name]
        )
        let filtered = InjuryLimitationGuardrailEngine.apply(
            to: program,
            library: library,
            trainingLimitations: [limitation]
        )
        let slots = filtered.blocks[0].weeklyTemplates[0].slots
        #expect(slots.filter { $0.modality != .cardio }.count >= 3)
        #expect(slots.last?.modality == .cardio)
        #expect(!slots.contains { $0.suggestedExerciseName == avoided.name })
    }

    @Test func refillRespectsSessionWorkingSetBudget() {
        let avoided = Exercise(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-222222222222")!,
            name: "Custom Avoid Lift",
            description: "",
            targetedMuscles: [.other]
        )
        let keepA = Exercise(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-333333333333")!,
            name: "Safe Keep A",
            description: "",
            targetedMuscles: [.chest]
        )
        let keepB = Exercise(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-444444444444")!,
            name: "Safe Keep B",
            description: "",
            targetedMuscles: [.lats]
        )
        let filler = Exercise(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-555555555555")!,
            name: "Safe Filler",
            description: "",
            targetedMuscles: [.biceps]
        )
        let library = [avoided, keepA, keepB, filler]
        let program = DynamicProgram(
            name: "Budget refill",
            blocks: [
                ProgramBlock(
                    name: "Block 1",
                    focus: BlockFocus(kind: .strength),
                    durationWeeks: 4,
                    weeklyTemplates: [
                        BlockWeeklyTemplate(
                            dayName: "Full",
                            focus: "Full",
                            slots: [
                                SplitBuilderEditableSlot(
                                    label: "Keep A",
                                    targetMuscleNames: ["Chest"],
                                    sets: 6,
                                    reps: "8-12",
                                    suggestedExerciseName: keepA.name,
                                    suggestedExerciseOverrideId: keepA.id
                                ),
                                SplitBuilderEditableSlot(
                                    label: "Keep B",
                                    targetMuscleNames: ["Lats"],
                                    sets: 6,
                                    reps: "8-12",
                                    suggestedExerciseName: keepB.name,
                                    suggestedExerciseOverrideId: keepB.id
                                ),
                                SplitBuilderEditableSlot(
                                    label: "Custom",
                                    targetMuscleNames: ["Other"],
                                    sets: 3,
                                    reps: "8-12",
                                    suggestedExerciseName: avoided.name,
                                    suggestedExerciseOverrideId: avoided.id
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
        let limitation = TrainingLimitation(
            region: .other,
            mode: .avoid,
            excludedExerciseIDs: [avoided.id],
            excludedExerciseNames: [avoided.name]
        )
        let filtered = InjuryLimitationGuardrailEngine.apply(
            to: program,
            library: library,
            trainingLimitations: [limitation],
            sessionDurationMinutes: 30
        )
        let strength = filtered.blocks[0].weeklyTemplates[0].slots.filter { $0.modality != .cardio }
        let workingSets = strength.reduce(0) { $0 + $1.sets }
        #expect(strength.count >= 3)
        #expect(workingSets <= SessionBudget.limits(forSessionMinutes: 30).maxStrengthWorkingSets)
        #expect(!strength.contains { $0.suggestedExerciseName == avoided.name })
    }

    @Test func refillTrimsExistingSetsWhenBudgetIsAlreadyFull() {
        let avoided = Exercise(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-666666666666")!,
            name: "Custom Avoid Lift",
            description: "",
            targetedMuscles: [.other]
        )
        let keepA = Exercise(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-777777777777")!,
            name: "Safe Keep A",
            description: "",
            targetedMuscles: [.chest]
        )
        let keepB = Exercise(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-888888888888")!,
            name: "Safe Keep B",
            description: "",
            targetedMuscles: [.lats]
        )
        let filler = Exercise(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-999999999999")!,
            name: "Safe Filler",
            description: "",
            targetedMuscles: [.biceps]
        )
        let library = [avoided, keepA, keepB, filler]
        let program = DynamicProgram(
            name: "Full budget refill",
            blocks: [
                ProgramBlock(
                    name: "Block 1",
                    focus: BlockFocus(kind: .strength),
                    durationWeeks: 4,
                    weeklyTemplates: [
                        BlockWeeklyTemplate(
                            dayName: "Full",
                            focus: "Full",
                            slots: [
                                SplitBuilderEditableSlot(
                                    label: "Keep A",
                                    targetMuscleNames: ["Chest"],
                                    sets: 7,
                                    reps: "8-12",
                                    suggestedExerciseName: keepA.name,
                                    suggestedExerciseOverrideId: keepA.id
                                ),
                                SplitBuilderEditableSlot(
                                    label: "Keep B",
                                    targetMuscleNames: ["Lats"],
                                    sets: 7,
                                    reps: "8-12",
                                    suggestedExerciseName: keepB.name,
                                    suggestedExerciseOverrideId: keepB.id
                                ),
                                SplitBuilderEditableSlot(
                                    label: "Custom",
                                    targetMuscleNames: ["Other"],
                                    sets: 3,
                                    reps: "8-12",
                                    suggestedExerciseName: avoided.name,
                                    suggestedExerciseOverrideId: avoided.id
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
        let limitation = TrainingLimitation(
            region: .other,
            mode: .avoid,
            excludedExerciseIDs: [avoided.id],
            excludedExerciseNames: [avoided.name]
        )
        let filtered = InjuryLimitationGuardrailEngine.apply(
            to: program,
            library: library,
            trainingLimitations: [limitation],
            sessionDurationMinutes: 30
        )
        let strength = filtered.blocks[0].weeklyTemplates[0].slots.filter { $0.modality != .cardio }
        let workingSets = strength.reduce(0) { $0 + $1.sets }
        #expect(strength.count >= 3)
        #expect(workingSets <= SessionBudget.limits(forSessionMinutes: 30).maxStrengthWorkingSets)
        #expect(!strength.contains { $0.suggestedExerciseName == avoided.name })
    }

    @Test func refillDoesNotTrimSetsWhenNoSafeCandidateRemains() {
        let avoided = Exercise(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-AAAAAAAAAAAA")!,
            name: "Custom Avoid Lift",
            description: "",
            targetedMuscles: [.other]
        )
        let keepA = Exercise(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-BBBBBBBBBBBB")!,
            name: "Safe Keep A",
            description: "",
            targetedMuscles: [.chest]
        )
        let keepB = Exercise(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-CCCCCCCCCCCC")!,
            name: "Safe Keep B",
            description: "",
            targetedMuscles: [.lats]
        )
        let library = [avoided, keepA, keepB]
        let program = DynamicProgram(
            name: "No refill candidate",
            blocks: [
                ProgramBlock(
                    name: "Block 1",
                    focus: BlockFocus(kind: .strength),
                    durationWeeks: 4,
                    weeklyTemplates: [
                        BlockWeeklyTemplate(
                            dayName: "Full",
                            focus: "Full",
                            slots: [
                                SplitBuilderEditableSlot(
                                    label: "Keep A",
                                    targetMuscleNames: ["Chest"],
                                    sets: 7,
                                    reps: "8-12",
                                    suggestedExerciseName: keepA.name,
                                    suggestedExerciseOverrideId: keepA.id
                                ),
                                SplitBuilderEditableSlot(
                                    label: "Keep B",
                                    targetMuscleNames: ["Lats"],
                                    sets: 7,
                                    reps: "8-12",
                                    suggestedExerciseName: keepB.name,
                                    suggestedExerciseOverrideId: keepB.id
                                ),
                                SplitBuilderEditableSlot(
                                    label: "Custom",
                                    targetMuscleNames: ["Other"],
                                    sets: 3,
                                    reps: "8-12",
                                    suggestedExerciseName: avoided.name,
                                    suggestedExerciseOverrideId: avoided.id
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
        let limitation = TrainingLimitation(
            region: .other,
            mode: .avoid,
            excludedExerciseIDs: [avoided.id],
            excludedExerciseNames: [avoided.name]
        )
        let filtered = InjuryLimitationGuardrailEngine.apply(
            to: program,
            library: library,
            trainingLimitations: [limitation],
            sessionDurationMinutes: 30
        )
        let strength = filtered.blocks[0].weeklyTemplates[0].slots.filter { $0.modality != .cardio }
        #expect(strength.map(\.suggestedExerciseName) == [keepA.name, keepB.name])
        #expect(strength.map(\.sets) == [7, 7])
    }
}

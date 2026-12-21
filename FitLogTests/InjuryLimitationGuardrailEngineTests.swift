//
//  InjuryLimitationGuardrailEngineTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct InjuryLimitationGuardrailEngineTests {
    private let library = StrengthExerciseSeed.allExercises()

    @Test func eachRegionFlagsAHighStressCatalogMovement() {
        let cases: [(InjuryLimitationRegion, String)] = [
            (.shoulder, "Overhead Barbell Press"),
            (.lowerBack, "Deadlift (Conventional)"),
            (.knee, "Back Squat (High Bar)"),
            (.elbow, "Barbell Bicep Curl"),
            (.wrist, "Farmer Carry"),
            (.hip, "Romanian Deadlift"),
            (.neck, "Barbell Shrug"),
            (.ankle, "Standing Calf Raise")
        ]

        for (region, name) in cases {
            let exercise = catalogExercise(name)
            let avoid = InjuryLimitation(region: region, severity: .avoid)
            let modify = InjuryLimitation(region: region, severity: .modifyLighten)

            let avoidDecision = InjuryLimitationGuardrailEngine.evaluate(
                exercise: exercise,
                library: library,
                limitations: [avoid]
            )
            guard case .avoid(let regions, _, _) = avoidDecision else {
                Issue.record("Expected avoid for \(region.displayTitle) / \(name), got \(avoidDecision)")
                continue
            }
            #expect(regions.contains(region))

            let modifyDecision = InjuryLimitationGuardrailEngine.evaluate(
                exercise: exercise,
                library: library,
                limitations: [modify]
            )
            guard case .modify(let modifyRegions, let cue) = modifyDecision else {
                Issue.record("Expected modify for \(region.displayTitle) / \(name), got \(modifyDecision)")
                continue
            }
            #expect(modifyRegions.contains(region))
            #expect(cue.contains("Modify / Lighten"))
        }
    }

    @Test func inactiveLimitationsAreIgnored() {
        let press = catalogExercise("Overhead Barbell Press")
        let inactive = InjuryLimitation(region: .shoulder, severity: .avoid, isActive: false)
        let decision = InjuryLimitationGuardrailEngine.evaluate(
            exercise: press,
            library: library,
            limitations: [inactive]
        )
        #expect(decision == .clear)
        #expect(
            InjuryLimitationGuardrailEngine.advisories(
                exerciseNames: [press.name],
                library: library,
                limitations: [inactive]
            ).isEmpty
        )
    }

    @Test func avoidSuggestsASaferLibrarySubstitution() throws {
        let press = catalogExercise("Overhead Barbell Press")
        let shoulder = InjuryLimitation(region: .shoulder, severity: .avoid)
        let swap = InjuryLimitationGuardrailEngine.suggestedSubstitution(
            for: press,
            library: library,
            limitations: [shoulder]
        )
        let resolved = try #require(swap)
        #expect(resolved.id != press.id)
        let swapDecision = InjuryLimitationGuardrailEngine.evaluate(
            exercise: resolved,
            library: library,
            limitations: [shoulder]
        )
        if case .avoid = swapDecision {
            Issue.record("Substitution \(resolved.name) still matches the shoulder avoid rule")
        }

        let lateral = catalogExercise("Lateral Raise")
        if let lateralSwap = InjuryLimitationGuardrailEngine.suggestedSubstitution(
            for: lateral,
            library: library,
            limitations: [shoulder]
        ) {
            #expect(lateralSwap.name != "Ab Crunch Machine")
            let shared = Set(lateral.targetedMuscles).intersection(lateralSwap.targetedMuscles)
            let samePattern = LimitationExerciseMatcher.inferredPattern(for: lateral)
                == LimitationExerciseMatcher.inferredPattern(for: lateralSwap)
            #expect(!shared.isEmpty || samePattern)
            let lateralDecision = InjuryLimitationGuardrailEngine.evaluate(
                exercise: lateralSwap,
                library: library,
                limitations: [shoulder]
            )
            if case .avoid = lateralDecision {
                Issue.record("Lateral Raise fallback \(lateralSwap.name) still matches the shoulder avoid rule")
            }
        }
    }

    @Test func modifyDoesNotHardBlockOrForceASwap() {
        let squat = catalogExercise("Back Squat (High Bar)")
        let decision = InjuryLimitationGuardrailEngine.evaluate(
            exercise: squat,
            library: library,
            limitations: [InjuryLimitation(region: .knee, severity: .modifyLighten)]
        )
        guard case .modify = decision else {
            Issue.record("Modify / Lighten should stay advisory")
            return
        }
        let advisories = InjuryLimitationGuardrailEngine.advisories(
            exerciseNames: [squat.name],
            library: library,
            limitations: [InjuryLimitation(region: .knee, severity: .modifyLighten)]
        )
        #expect(advisories.count == 1)
        #expect(advisories[0].isBlocking == false)
        #expect(advisories[0].substitutionName == nil)
    }

    @Test func emptyLimitationsAndUnknownExercisesStayClear() {
        let press = catalogExercise("Overhead Barbell Press")
        #expect(
            InjuryLimitationGuardrailEngine.evaluate(
                exercise: press,
                library: library,
                limitations: []
            ) == .clear
        )
        #expect(
            InjuryLimitationGuardrailEngine.advisories(
                exerciseNames: ["Not A Real Lift"],
                library: library,
                limitations: [InjuryLimitation(region: .shoulder, severity: .avoid)]
            ).isEmpty
        )
        #expect(
            InjuryLimitationGuardrailEngine.suggestedSubstitution(
                for: press,
                library: [],
                limitations: [InjuryLimitation(region: .shoulder, severity: .avoid)]
            ) == nil
        )
    }

    @Test func applySubstitutesAvoidMatchesAndLeavesModifyInPlace() {
        let proposal = WorkoutSplitProposal(
            rationale: "test",
            sessionsPerWeek: 3,
            preferredWeekdays: [2, 4, 6],
            workouts: [
                WorkoutSplitProposalDay(
                    name: "Push",
                    focus: "Push",
                    exercises: [
                        WorkoutSplitProposalExerciseItem(name: "Overhead Barbell Press", sets: 3, reps: "8-12")
                    ],
                    slots: [
                        WorkoutSplitProposalSlotItem(
                            label: "Vertical push",
                            targetMuscleNames: ["Shoulders"],
                            sets: 3,
                            reps: "8-12",
                            suggestedExerciseName: "Overhead Barbell Press"
                        ),
                        WorkoutSplitProposalSlotItem(
                            label: "Squat",
                            targetMuscleNames: ["Quads"],
                            sets: 3,
                            reps: "5",
                            suggestedExerciseName: "Back Squat (High Bar)"
                        )
                    ]
                )
            ]
        )

        let filtered = InjuryLimitationGuardrailEngine.apply(
            to: proposal,
            library: library,
            limitations: [
                InjuryLimitation(region: .shoulder, severity: .avoid),
                InjuryLimitation(region: .knee, severity: .modifyLighten)
            ]
        )
        let day = filtered.workouts[0]
        #expect(day.slots.contains { $0.suggestedExerciseName == "Back Squat (High Bar)" })
        #expect(!day.slots.contains { $0.suggestedExerciseName == "Overhead Barbell Press" })
        #expect(!day.exercises.contains { $0.name == "Overhead Barbell Press" })

        for name in day.slots.compactMap(\.suggestedExerciseName) + day.exercises.map(\.name) {
            guard let exercise = library.first(where: { $0.name == name }) else { continue }
            if case .avoid = InjuryLimitationGuardrailEngine.evaluate(
                exercise: exercise,
                library: library,
                limitations: [InjuryLimitation(region: .shoulder, severity: .avoid)]
            ) {
                Issue.record("Generated output still contains Avoid exercise \(name)")
            }
        }
    }

    @Test func otherRegionFlagsExcludedExerciseIDsAndNames() {
        let squat = catalogExercise("Back Squat (High Bar)")
        let bench = catalogExercise("Barbell Bench Press")
        let byID = TrainingLimitation(
            region: .other,
            mode: .avoid,
            excludedExerciseIDs: [squat.id]
        )
        let byName = TrainingLimitation(
            region: .other,
            mode: .avoid,
            excludedExerciseNames: [squat.name]
        )

        guard case .avoid = InjuryLimitationGuardrailEngine.evaluate(
            exercise: squat,
            library: library,
            trainingLimitations: [byID]
        ) else {
            Issue.record(".other + excludedExerciseIDs should flag Avoid")
            return
        }
        guard case .avoid = InjuryLimitationGuardrailEngine.evaluate(
            exercise: squat,
            library: library,
            trainingLimitations: [byName]
        ) else {
            Issue.record(".other + excludedExerciseNames should flag Avoid")
            return
        }
        #expect(
            InjuryLimitationGuardrailEngine.evaluate(
                exercise: bench,
                library: library,
                trainingLimitations: [byID]
            ) == .clear
        )
        #expect(
            InjuryLimitationGuardrailEngine.advisories(
                exerciseNames: [squat.name],
                library: library,
                trainingLimitations: [byID]
            ).count == 1
        )
    }

    @Test func movementPatternsAndAllowedExerciseIDsArePreserved() {
        let squat = catalogExercise("Back Squat (High Bar)")
        let press = catalogExercise("Overhead Barbell Press")
        let hingeOnly = TrainingLimitation(
            region: .knee,
            movementPatterns: [.hinge],
            mode: .avoid
        )
        #expect(
            InjuryLimitationGuardrailEngine.evaluate(
                exercise: squat,
                library: library,
                trainingLimitations: [hingeOnly]
            ) == .clear
        )

        let allowedPress = TrainingLimitation(
            region: .shoulder,
            mode: .avoid,
            allowedExerciseIDs: [press.id]
        )
        #expect(
            InjuryLimitationGuardrailEngine.evaluate(
                exercise: press,
                library: library,
                trainingLimitations: [allowedPress]
            ) == .clear
        )
        #expect(
            InjuryLimitationGuardrailEngine.advisories(
                exerciseNames: [press.name],
                library: library,
                trainingLimitations: [allowedPress]
            ).isEmpty
        )
    }

    @Test func promptAddendumStaysConciseAndActiveOnly() {
        let prompt = InjuryLimitationGuardrailEngine.promptAddendum(
            limitations: [
                InjuryLimitation(region: .shoulder, severity: .avoid, note: "overhead"),
                InjuryLimitation(region: .knee, severity: .modifyLighten),
                InjuryLimitation(region: .neck, severity: .avoid, isActive: false)
            ]
        )
        #expect(prompt.contains("Shoulder: Avoid"))
        #expect(prompt.contains("Knee: Modify / Lighten"))
        #expect(!prompt.contains("Neck"))
        #expect(prompt.count <= InjuryLimitationGuardrailEngine.maxPromptCharacters)
        #expect(InjuryLimitationGuardrailEngine.promptAddendum(limitations: []) == "")
        #expect(
            InjuryLimitationGuardrailEngine.summaryChipText(
                limitations: [InjuryLimitation(region: .lowerBack, severity: .avoid)]
            ) == "Lower back (avoid)"
        )
    }

    private func catalogExercise(_ name: String) -> Exercise {
        guard let exercise = library.first(where: { $0.name == name }) else {
            Issue.record("Missing built-in exercise \(name)")
            return Exercise(id: UUID(), name: name, description: "", targetedMuscles: [.other])
        }
        return exercise
    }
}

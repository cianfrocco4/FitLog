//
//  TrainingLimitationsPR2Tests.swift
//  FitLogTests
//
//  Remaining v1.4 Training Limitations cases: O11–O13, D1–D6, S6–S7.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

struct TrainingLimitationsPR2Tests {

    // MARK: - O11

    @Test func o11_showsBeatPreviousFalseForAvoidAndModify() {
        #expect(
            ComebackSuggestionPresentation.showsBeatPrevious(
                comebackTier: .none,
                isScheduledDeload: false,
                hasIncreaseSuggestion: true,
                limitationMatch: .avoid(regions: [.shoulder])
            ) == false
        )
        #expect(
            ComebackSuggestionPresentation.showsBeatPrevious(
                comebackTier: .none,
                isScheduledDeload: false,
                hasIncreaseSuggestion: true,
                limitationMatch: .modifyCapLoad(regions: [.knee])
            ) == false
        )
        #expect(
            ComebackSuggestionPresentation.showsBeatPrevious(
                comebackTier: .none,
                isScheduledDeload: false,
                hasIncreaseSuggestion: true,
                limitationMatch: .none
            )
        )
    }

    @Test func o11_adjustedSuggestionSuppressesIncreases() {
        let increase = InlineProgressionTarget(
            weight: 140,
            reps: 8,
            rpe: 8,
            hint: "Linear +5 lb",
            suggestsPRAttempt: true
        )
        let avoided = ComebackSuggestionPresentation.adjustedSuggestion(
            advisorSuggestion: increase,
            comebackTier: .none,
            daysSinceLastPerformed: nil,
            lastWorkingWeightLb: 135,
            recommendation: nil,
            isScheduledDeload: false,
            limitationMatch: .avoid(regions: [.shoulder])
        )
        #expect(avoided == nil)

        let capped = ComebackSuggestionPresentation.adjustedSuggestion(
            advisorSuggestion: increase,
            comebackTier: .none,
            daysSinceLastPerformed: nil,
            lastWorkingWeightLb: 135,
            recommendation: nil,
            isScheduledDeload: false,
            limitationMatch: .modifyCapLoad(regions: [.shoulder])
        )
        #expect(capped?.weight == 135)
        #expect((capped?.rpe ?? 99) <= 7.0)
        #expect(capped?.suggestsPRAttempt == false)
    }

    // MARK: - O12 / O13

    @Test func o12_modifyHoldWhenNoComebackDaysAndAvoidReturnsNil() {
        let log = makeLog(name: "Bench Press", reps: "8")
        let last = workingSets(weight: 135, reps: 8)
        let held = ProgressionAdvisor.suggest(
            for: log,
            lastWorkingSets: last,
            exerciseRole: .compound,
            daysSinceLastPerformed: nil,
            limitationMatch: .modifyCapLoad(regions: [.shoulder])
        )
        #expect(held?.weight == 135)
        #expect(held?.reps == 8)
        #expect((held?.rpe ?? 99) <= 7.0)
        #expect(held?.suggestsPRAttempt == false)

        let avoided = ProgressionAdvisor.suggest(
            for: log,
            lastWorkingSets: last,
            exerciseRole: .compound,
            daysSinceLastPerformed: nil,
            limitationMatch: .avoid(regions: [.shoulder])
        )
        #expect(avoided == nil)

        let unrestricted = ProgressionAdvisor.suggest(
            for: log,
            lastWorkingSets: last,
            exerciseRole: .compound,
            daysSinceLastPerformed: nil
        )
        #expect(unrestricted?.weight == 140)
    }

    @Test func o13_modifyKeepsLighterComebackTarget() {
        let log = makeLog(name: "Bench Press", reps: "8")
        let last = workingSets(weight: 200, reps: 8)
        let comeback = ProgressionAdvisor.suggest(
            for: log,
            lastWorkingSets: last,
            exerciseRole: .compound,
            daysSinceLastPerformed: 28
        )
        let modified = ProgressionAdvisor.suggest(
            for: log,
            lastWorkingSets: last,
            exerciseRole: .compound,
            daysSinceLastPerformed: 28,
            limitationMatch: .modifyCapLoad(regions: [.shoulder])
        )
        #expect(comeback != nil)
        #expect(modified != nil)
        #expect((modified?.weight ?? 999) <= (comeback?.weight ?? 0) + 0.000_1)
        #expect((modified?.weight ?? 999) < 200)
        #expect((modified?.rpe ?? 99) <= 7.0)
        #expect(modified?.suggestsPRAttempt == false)
    }

    // MARK: - D1 / D2

    @Test @MainActor func d1_contextPopulatesLimitationSummaryAndFlaggedExercises() throws {
        let dataVM = try makeManager()
        let bench = catalogExercise("Barbell Bench Press", muscles: [.chest, .frontDelts], pattern: .horizontalPush)
        dataVM.globalExercises = [bench]
        let workout = Workout(
            id: UUID(),
            name: "Push",
            exercises: [
                WorkoutExercise(id: UUID(), exercise: bench, defaultRestTime: 90, recommendedSets: 4, recommendedReps: "8")
            ]
        )
        let limitation = TrainingLimitation(
            region: .shoulder,
            mode: .avoid,
            note: "pressing feels cranky\nignore this"
        )
        let context = DailyAdjustViewModel().buildContext(
            dataVM: dataVM,
            readinessScore: nil,
            plannedWorkout: workout,
            activeLimitations: [limitation]
        )
        #expect(context.activeLimitationsSummary.contains("Shoulder: avoid"))
        #expect(context.activeLimitationsSummary.contains("note:"))
        #expect(context.activeLimitationsSummary.contains("pressing feels cranky"))
        #expect(context.activeLimitationsSummary.contains("\n") == false)
        #expect(context.flaggedPlannedExercises.count == 1)
        #expect(context.flaggedPlannedExercises.first?.name == dataVM.displayName(for: workout.exercises[0]))
        #expect(context.flaggedPlannedExercises.first?.mode == .avoid)
        #expect(context.flaggedPlannedExercises.first?.regions == [.shoulder])
    }

    @Test @MainActor func d2_zeroLimitationsKeepSummaryEmptyAndOmitPromptLines() throws {
        let dataVM = try makeManager()
        let context = DailyAdjustViewModel().buildContext(
            dataVM: dataVM,
            readinessScore: nil,
            plannedWorkout: nil,
            activeLimitations: []
        )
        #expect(context.activeLimitationsSummary.isEmpty || context.activeLimitationsSummary == "none")
        #expect(context.flaggedPlannedExercises.isEmpty)
        #expect(DailyAdjustLimitationPrompt.extraLines(for: context).isEmpty)

        let baseline = DailyAdjustHeuristics.proposal(for: DailyAdjustContextPack(
            dayKey: "2026-12-20",
            readinessScore: 80,
            readinessSummary: "Good",
            plannedWorkoutName: "Push",
            plannedWorkoutDetail: "Bench",
            recentLoadSummary: "normal",
            userNote: "",
            hasDynamicProgram: true
        ))
        #expect(baseline.summary == "You're good to train as planned.")
        #expect(baseline.changes.contains(where: { $0.kind == .keepAsPlanned }))
        #expect(baseline.changes.contains(where: { $0.detail.contains("limitation") }) == false)
    }

    // MARK: - D3 / D4 / D5

    @Test func d3_goodReadinessAvoidFlagAppendsSwapNoteAndUpdatesSummary() {
        var context = DailyAdjustContextPack(
            dayKey: "2026-12-20",
            readinessScore: 82,
            readinessSummary: "Good",
            plannedWorkoutName: "Push",
            plannedWorkoutDetail: "Bench",
            recentLoadSummary: "normal",
            userNote: "",
            hasDynamicProgram: true
        )
        context.flaggedPlannedExercises = [
            FlaggedPlannedExercise(name: "Bench Press", mode: .avoid, regions: [.shoulder])
        ]
        let proposal = DailyAdjustHeuristics.proposal(for: context)
        #expect(proposal.changes.contains(where: { $0.kind == .keepAsPlanned }))
        #expect(proposal.changes.contains(where: {
            $0.kind == .swapFocusNote && $0.detail.contains("Bench Press") && $0.detail.contains("avoid")
        }))
        #expect(proposal.summary == "Train as planned, with swaps for exercises matching your limitations.")
    }

    @Test func d4_lowReadinessKeepsLighterChangesAndAppendsModifyCap() {
        var context = DailyAdjustContextPack(
            dayKey: "2026-12-20",
            readinessScore: 30,
            readinessSummary: "Low",
            plannedWorkoutName: "Legs",
            plannedWorkoutDetail: "Squat",
            recentLoadSummary: "high",
            userNote: "",
            hasDynamicProgram: true,
            readinessComponentCount: 4
        )
        context.flaggedPlannedExercises = [
            FlaggedPlannedExercise(name: "Back Squat", mode: .modifyCapLoad, regions: [.knee])
        ]
        let proposal = DailyAdjustHeuristics.proposal(for: context)
        #expect(proposal.changes.contains(where: { $0.kind == .makeLighter }))
        #expect(proposal.changes.contains(where: {
            $0.kind == .swapFocusNote && $0.detail.contains("Back Squat") && $0.detail.contains("RPE")
        }))
    }

    @Test func d5_moreThanThreeFlaggedExercisesCapsLimitationChanges() {
        var context = DailyAdjustContextPack(
            dayKey: "2026-12-20",
            readinessScore: 80,
            readinessSummary: "Good",
            plannedWorkoutName: "Full Body",
            plannedWorkoutDetail: "Many",
            recentLoadSummary: "normal",
            userNote: "",
            hasDynamicProgram: true
        )
        context.flaggedPlannedExercises = [
            FlaggedPlannedExercise(name: "Bench Press", mode: .avoid, regions: [.shoulder]),
            FlaggedPlannedExercise(name: "Overhead Press", mode: .avoid, regions: [.shoulder]),
            FlaggedPlannedExercise(name: "Dip", mode: .avoid, regions: [.shoulder]),
            FlaggedPlannedExercise(name: "Push Up", mode: .avoid, regions: [.shoulder])
        ]
        let proposal = DailyAdjustHeuristics.proposal(for: context)
        let limitationChanges = proposal.changes.filter { $0.kind == .swapFocusNote }
        #expect(limitationChanges.count == 3)
        #expect(limitationChanges.last?.detail.contains("+1 more") == true)
    }

    // MARK: - D6

    @Test @MainActor func d6_limitationSwapFocusNotesDoNotMutateTemplates() throws {
        let dataVM = try makeManager()
        let bench = catalogExercise("Barbell Bench Press", muscles: [.chest], pattern: .horizontalPush)
        let workout = Workout(
            id: UUID(),
            name: "Push",
            exercises: [
                WorkoutExercise(id: UUID(), exercise: bench, defaultRestTime: 90, recommendedSets: 4, recommendedReps: "8")
            ]
        )
        dataVM.userWorkouts = [workout]
        let before = dataVM.userWorkouts
        let proposal = DailyAdjustmentProposal(
            summary: "Train as planned, with swaps for exercises matching your limitations.",
            changes: [
                DailyAdjustmentChange(kind: .keepAsPlanned, detail: "Run Push as scheduled."),
                DailyAdjustmentChange(
                    kind: .swapFocusNote,
                    detail: "Bench Press matches your Shoulder limitation (avoid). Consider swapping it in the workout."
                )
            ],
            rationale: "Limitations are recommendations only.",
            disclaimerAck: true,
            routeUsed: .heuristic
        )
        _ = DailyAdjustApplier.apply(
            proposal,
            dataVM: dataVM,
            dayKey: TrainingProgramState.dayKey(for: Date())
        )
        #expect(dataVM.userWorkouts == before)
        #expect(dataVM.userWorkouts.first?.exercises.first?.recommendedSets == 4)
        #expect(dataVM.userWorkouts.first?.exercises.count == 1)
    }

    // MARK: - S6 / S7

    @Test func s6_substitutionCandidatesExcludeAvoidMatchedExercises() {
        let source = Exercise(id: UUID(), name: "Cable Fly", description: "", targetedMuscles: [.chest], movementPattern: .horizontalPush)
        let bench = catalogExercise("Barbell Bench Press", muscles: [.chest, .triceps], pattern: .horizontalPush)
        let machine = Exercise(
            id: UUID(),
            name: "Machine Chest Press",
            description: "",
            targetedMuscles: [.chest],
            movementPattern: .horizontalPush
        )
        let limitations = [TrainingLimitation(region: .shoulder, mode: .avoid)]
        let unfiltered = ExerciseSubstitutionService.candidates(for: source, in: [bench, machine, source])
        #expect(unfiltered.contains(where: { $0.id == bench.id }))

        let filtered = ExerciseSubstitutionService.candidates(
            for: source,
            in: [bench, machine, source],
            limitations: limitations
        )
        #expect(filtered.contains(where: { $0.id == bench.id }) == false)
        for candidate in filtered {
            #expect(
                LimitationExerciseMatcher.match(exercise: candidate, limitations: limitations)
                    != .avoid(regions: [.shoulder])
            )
        }
    }

    @Test @MainActor func s7_swapCatalogDropsAvoidMatchesAndUnchangedWhenEmpty() throws {
        let dataVM = try makeManager()
        let bench = catalogExercise("Barbell Bench Press", muscles: [.chest, .triceps], pattern: .horizontalPush)
        let fly = Exercise(id: UUID(), name: "Cable Fly", description: "", targetedMuscles: [.chest])
        let curl = Exercise(id: UUID(), name: "Curl", description: "", targetedMuscles: [.biceps])
        dataVM.globalExercises = [bench, fly, curl]

        let empty = CoachSnapshotBuilder.swapCandidateCatalog(
            library: dataVM.globalExercises,
            displayName: { dataVM.resolvedDisplayName(for: $0) },
            seedMuscles: [.chest],
            excluding: [],
            activeLimitations: []
        )
        #expect(empty.contains(where: { $0.exerciseId == bench.id }))
        #expect(empty.contains(where: { $0.exerciseId == fly.id }))

        let avoided = CoachSnapshotBuilder.swapCandidateCatalog(
            library: dataVM.globalExercises,
            displayName: { dataVM.resolvedDisplayName(for: $0) },
            seedMuscles: [.chest],
            excluding: [],
            activeLimitations: [TrainingLimitation(region: .shoulder, mode: .avoid)]
        )
        #expect(avoided.contains(where: { $0.exerciseId == bench.id }) == false)
        #expect(avoided.contains(where: { $0.exerciseId == curl.id }) == false)
    }

    // MARK: - Swap handoff

    @Test @MainActor func swapHandoffOpensOnlyWhenTodaysPlannedWorkoutIsActive() throws {
        let dataVM = try makeManager()
        let bench = catalogExercise("Barbell Bench Press", muscles: [.chest, .triceps], pattern: .horizontalPush)
        dataVM.globalExercises = [bench]
        let planned = Workout(
            id: UUID(),
            name: "Push",
            exercises: [
                WorkoutExercise(id: UUID(), exercise: bench, defaultRestTime: 90, recommendedSets: 4, recommendedReps: "8")
            ]
        )
        let other = Workout(
            id: UUID(),
            name: "Upper",
            exercises: [
                WorkoutExercise(id: UUID(), exercise: bench, defaultRestTime: 90, recommendedSets: 3, recommendedReps: "8")
            ]
        )
        let item = FlaggedPlannedExercise(
            name: dataVM.displayName(for: planned.exercises[0]),
            mode: .avoid,
            regions: [.shoulder],
            exerciseId: bench.id
        )
        let currentVM = CurrentWorkoutSessionViewModel(dataManager: dataVM)
        defer { currentVM.cancelWorkout() }

        #expect(
            LimitationSwapHandoff.canOpenSwap(
                for: item,
                currentVM: currentVM,
                displayName: { dataVM.displayName(for: $0) },
                plannedWorkout: planned,
                planRef: .workout(planned.id)
            ) == false
        )
        #expect(
            LimitationSwapHandoff.unavailableSwapMessage(
                for: item,
                currentVM: currentVM,
                displayName: { dataVM.displayName(for: $0) },
                plannedWorkout: planned,
                planRef: .workout(planned.id)
            ) == "Start this workout to swap"
        )

        currentVM.startWorkout(other, sessionPlanOrigin: .workout(other.id))
        #expect(
            LimitationSwapHandoff.canOpenSwap(
                for: item,
                currentVM: currentVM,
                displayName: { dataVM.displayName(for: $0) },
                plannedWorkout: planned,
                planRef: .workout(planned.id)
            ) == false
        )
        #expect(
            LimitationSwapHandoff.requestSwap(
                for: item,
                currentVM: currentVM,
                displayName: { dataVM.displayName(for: $0) },
                plannedWorkout: planned,
                planRef: .workout(planned.id),
                openWorkoutSheet: nil
            ) == false
        )
        #expect(currentVM.pendingSwapExerciseIndex == nil)
        #expect(
            LimitationSwapHandoff.unavailableSwapMessage(
                for: item,
                currentVM: currentVM,
                displayName: { dataVM.displayName(for: $0) },
                plannedWorkout: planned,
                planRef: .workout(planned.id)
            ) == "Finish the current workout to swap today's plan"
        )

        currentVM.cancelWorkout()
        currentVM.startWorkout(planned, sessionPlanOrigin: .workout(planned.id))
        #expect(
            LimitationSwapHandoff.canOpenSwap(
                for: item,
                currentVM: currentVM,
                displayName: { dataVM.displayName(for: $0) },
                plannedWorkout: planned,
                planRef: .workout(planned.id)
            )
        )
        #expect(
            LimitationSwapHandoff.requestSwap(
                for: item,
                currentVM: currentVM,
                displayName: { dataVM.displayName(for: $0) },
                plannedWorkout: planned,
                planRef: .workout(planned.id),
                openWorkoutSheet: nil
            )
        )
        #expect(currentVM.pendingSwapExerciseIndex == 0)
    }

    @Test @MainActor func swapHandoffMatchesFlexibleSessionWithoutMintingANewInstanceId() throws {
        let dataVM = try makeManager()
        let bench = catalogExercise("Barbell Bench Press", muscles: [.chest, .triceps], pattern: .horizontalPush)
        dataVM.globalExercises = [bench]
        let planned = Workout(
            id: UUID(),
            name: "Push",
            exercises: [
                WorkoutExercise(
                    id: UUID(),
                    resolution: .flexible(
                        SlotBlueprint(
                            label: "Press",
                            targetedMuscles: [.chest],
                            defaultExerciseId: bench.id
                        )
                    ),
                    defaultRestTime: 90,
                    recommendedSets: 4,
                    recommendedReps: "8"
                )
            ]
        )
        let sessionWorkout = dataVM.sessionInstance(from: planned)
        #expect(sessionWorkout.id != planned.id)
        let resolved = try #require(sessionWorkout.exercises.first)
        let item = FlaggedPlannedExercise(
            name: dataVM.displayName(for: resolved),
            mode: .avoid,
            regions: [.shoulder],
            exerciseId: resolved.exerciseId
        )
        let currentVM = CurrentWorkoutSessionViewModel(dataManager: dataVM)
        defer { currentVM.cancelWorkout() }

        currentVM.startWorkout(sessionWorkout, sessionPlanOrigin: .workout(planned.id))
        #expect(
            LimitationSwapHandoff.canOpenSwap(
                for: item,
                currentVM: currentVM,
                displayName: { dataVM.displayName(for: $0) },
                plannedWorkout: planned,
                planRef: .workout(planned.id)
            )
        )
        #expect(
            LimitationSwapHandoff.canOpenSwap(
                for: item,
                currentVM: currentVM,
                displayName: { dataVM.displayName(for: $0) },
                plannedWorkout: planned,
                planRef: nil
            )
        )
        #expect(
            LimitationSwapHandoff.requestSwap(
                for: item,
                currentVM: currentVM,
                displayName: { dataVM.displayName(for: $0) },
                plannedWorkout: planned,
                planRef: nil,
                openWorkoutSheet: nil
            )
        )
        #expect(currentVM.pendingSwapExerciseIndex == 0)
    }

    // MARK: - Helpers

    @MainActor
    private func makeManager() throws -> DataManager {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        let dataVM = DataManager(modelContainer: container)
        dataVM.eraseAllAppData(createSafetyBackup: false)
        return dataVM
    }

    private func catalogExercise(
        _ name: String,
        muscles: [MuscleGroup],
        pattern: MovementPattern
    ) -> Exercise {
        if let seeded = StrengthExerciseSeed.allExercises().first(where: { $0.name == name }) {
            return seeded
        }
        return Exercise(
            id: UUID(),
            name: name,
            description: "",
            targetedMuscles: muscles,
            movementPattern: pattern
        )
    }

    private func makeLog(name: String, reps: String) -> ExerciseLog {
        ExerciseLog(
            id: UUID(),
            workoutExercise: WorkoutExercise(
                id: UUID(),
                resolution: .concrete(ExerciseSnapshot(exerciseId: UUID(), nameAtTimeOfLog: name)),
                defaultRestTime: 180,
                recommendedSets: 3,
                recommendedReps: reps
            ),
            loggedSets: []
        )
    }

    private func workingSets(weight: Double, reps: Int) -> [LoggedSet] {
        [
            LoggedSet(id: UUID(), weight: weight, reps: reps, restTime: 180, timestamp: Date(), setType: .working, rpe: 8.0)
        ]
    }
}

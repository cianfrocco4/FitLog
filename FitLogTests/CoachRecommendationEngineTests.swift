//
//  CoachRecommendationEngineTests.swift
//  FitLogTests
//

import SwiftData
import XCTest
@testable import FitLog

final class CoachRecommendationEngineTests: XCTestCase {

    func testMuscleGainFourDaysRecommendsUpperLower() {
        let intake = CoachIntakeSnapshot(
            primaryGoal: CoachGoalPick.buildMuscle.rawValue,
            experienceLevel: CoachExperiencePick.intermediate.rawValue,
            sessionsPerWeek: 4
        )
        let blueprint = CoachRecommendationEngine.buildBlueprint(from: intake)

        XCTAssertEqual(blueprint.splitPreference, CoachSplitPick.upperLower.rawValue)
        XCTAssertEqual(blueprint.sessionsPerWeek, 4)
        XCTAssertEqual(blueprint.totalWeeks, 12)
        XCTAssertNotEqual(blueprint.cardioConfiguration.preference, .none)
    }

    func testFatLossEnablesCardioWithAppropriateGoal() {
        let intake = CoachIntakeSnapshot(
            primaryGoal: CoachGoalPick.fatLoss.rawValue,
            experienceLevel: CoachExperiencePick.intermediate.rawValue,
            sessionsPerWeek: 4
        )
        let blueprint = CoachRecommendationEngine.buildBlueprint(from: intake)

        XCTAssertEqual(blueprint.cardioConfiguration.goal, .fatLoss)
        XCTAssertTrue(blueprint.cardioConfiguration.preference.includesPostWorkoutFinishers
            || blueprint.cardioConfiguration.preference.includesDedicatedCardioDays)
        XCTAssertEqual(blueprint.totalWeeks, 8)
        XCTAssertFalse(blueprint.isPeriodized)
    }

    func testBeginnerUsesConservativeSinglePhasePlan() {
        let intake = CoachIntakeSnapshot(
            primaryGoal: CoachGoalPick.general.rawValue,
            experienceLevel: CoachExperiencePick.beginner.rawValue,
            sessionsPerWeek: 3
        )
        let blueprint = CoachRecommendationEngine.buildBlueprint(from: intake)

        XCTAssertEqual(blueprint.splitPreference, CoachSplitPick.fullBody.rawValue)
        XCTAssertFalse(blueprint.isPeriodized)
        XCTAssertEqual(blueprint.totalWeeks, 8)
    }

    func testAdvancedFiveDaysMuscleAllowsBroSplit() {
        let intake = CoachIntakeSnapshot(
            primaryGoal: CoachGoalPick.buildMuscle.rawValue,
            experienceLevel: CoachExperiencePick.advanced.rawValue,
            sessionsPerWeek: 5
        )
        let blueprint = CoachRecommendationEngine.buildBlueprint(from: intake)

        XCTAssertEqual(blueprint.splitPreference, CoachSplitPick.broSplit.rawValue)
        XCTAssertEqual(blueprint.totalWeeks, 12)
    }

    func testGoalsProduceDistinctBlueprints() {
        let base = CoachIntakeSnapshot(
            experienceLevel: CoachExperiencePick.intermediate.rawValue,
            sessionsPerWeek: 4,
            equipment: CoachEquipmentPick.fullGym.rawValue,
            sessionDurationMinutes: 60
        )

        var muscle = base
        muscle.primaryGoal = CoachGoalPick.buildMuscle.rawValue
        var strength = base
        strength.primaryGoal = CoachGoalPick.strength.rawValue
        var fat = base
        fat.primaryGoal = CoachGoalPick.fatLoss.rawValue
        var athletic = base
        athletic.primaryGoal = CoachGoalPick.performance.rawValue

        let muscleBP = CoachRecommendationEngine.buildBlueprint(from: muscle)
        let strengthBP = CoachRecommendationEngine.buildBlueprint(from: strength)
        let fatBP = CoachRecommendationEngine.buildBlueprint(from: fat)
        let athleticBP = CoachRecommendationEngine.buildBlueprint(from: athletic)

        XCTAssertNotEqual(muscleBP.intensityStyle, strengthBP.intensityStyle)
        XCTAssertNotEqual(muscleBP.blockSpecs.first?.title, strengthBP.blockSpecs.first?.title)
        XCTAssertEqual(muscleBP.totalWeeks, 12)
        XCTAssertEqual(strengthBP.totalWeeks, 12)
        XCTAssertEqual(fatBP.totalWeeks, 8)
        XCTAssertEqual(athleticBP.totalWeeks, 10)
        XCTAssertEqual(fatBP.cardioConfiguration.goal, .fatLoss)
        XCTAssertEqual(athleticBP.cardioConfiguration.goal, .enduranceBuilding)

        let muscleDirective = muscleBP.toGenerationRequest().splitInput.goalProgrammingDirective
        let strengthDirective = strengthBP.toGenerationRequest().splitInput.goalProgrammingDirective
        XCTAssertFalse(muscleDirective.isEmpty)
        XCTAssertFalse(strengthDirective.isEmpty)
        XCTAssertNotEqual(muscleDirective, strengthDirective)
        XCTAssertTrue(muscleDirective.localizedCaseInsensitiveContains("hypertrophy"))
        XCTAssertTrue(strengthDirective.localizedCaseInsensitiveContains("stronger")
            || strengthDirective.localizedCaseInsensitiveContains("strength"))
    }

    func testBlueprintMapsToGenerationRequest() {
        let intake = CoachIntakeSnapshot(
            primaryGoal: CoachGoalPick.strength.rawValue,
            experienceLevel: CoachExperiencePick.intermediate.rawValue,
            sessionsPerWeek: 4,
            equipment: CoachEquipmentPick.fullGym.rawValue,
            sessionDurationMinutes: 45,
            priorityMusclesOrLiftsNotes: "Squat and deadlift"
        )
        let blueprint = CoachRecommendationEngine.buildBlueprint(from: intake)
        let request = blueprint.toGenerationRequest()

        XCTAssertEqual(request.splitInput.primaryGoal, intake.primaryGoal)
        XCTAssertEqual(request.splitInput.sessionsPerWeek, 4)
        XCTAssertEqual(request.splitInput.splitPreference, blueprint.splitPreference)
        XCTAssertEqual(request.programName, blueprint.programName)
        XCTAssertEqual(request.splitInput.sessionDurationMinutes, 45)
        XCTAssertEqual(request.splitInput.priorityMusclesOrLiftsNotes, "Squat and deadlift")
        XCTAssertFalse(request.splitInput.goalProgrammingDirective.isEmpty)
        XCTAssertFalse(request.blockSpecs.isEmpty)
        XCTAssertEqual(request.splitInput.desiredWorkoutRotationLength, 4)
        XCTAssertEqual(request.splitInput.variationMode, SplitBuilderVariationMode.custom.rawValue)
    }

    func testGuidedCoachDefaultsTemplateCountToSessionsPerWeekForPPL() {
        var intake = CoachIntakeSnapshot(
            primaryGoal: CoachGoalPick.buildMuscle.rawValue,
            experienceLevel: CoachExperiencePick.intermediate.rawValue,
            sessionsPerWeek: 4
        )
        intake.cardioFollowUpPreference = .none
        var blueprint = CoachRecommendationEngine.buildBlueprint(from: intake)
        blueprint.splitPreference = CoachSplitPick.pushPullLegs.rawValue
        blueprint.cardioConfiguration.preference = .none
        let request = blueprint.toGenerationRequest()
        XCTAssertEqual(request.splitInput.desiredWorkoutRotationLength, 4)

        let library = StrengthExerciseSeed.allExercises()
        let proposal = DynamicProgramMapper.localWorkoutSplitProposal(from: request.splitInput, library: library)
        let program = DynamicProgramMapper.singleBlock(from: proposal, request: request, library: library)
        XCTAssertEqual(program.blocks[0].weeklyTemplates.count, 4)
    }

    func testGuidedCoachCountsDedicatedCardioDaysInsideSessionsPerWeek() {
        var intake = CoachIntakeSnapshot(
            primaryGoal: CoachGoalPick.fatLoss.rawValue,
            experienceLevel: CoachExperiencePick.intermediate.rawValue,
            sessionsPerWeek: 5
        )
        intake.cardioFollowUpPreference = .dedicatedDays
        var blueprint = CoachRecommendationEngine.buildBlueprint(from: intake)
        blueprint.cardioConfiguration.preference = .dedicatedDays
        blueprint.cardioConfiguration.dedicatedDayCount = 2
        let request = blueprint.toGenerationRequest()
        XCTAssertEqual(request.splitInput.desiredWorkoutRotationLength, 3)

        let library = StrengthExerciseSeed.allExercises() + CardioExerciseSeed.allExercises()
        let proposal = DynamicProgramMapper.localWorkoutSplitProposal(from: request.splitInput, library: library)
        let program = DynamicProgramMapper.singleBlock(from: proposal, request: request, library: library)
        XCTAssertEqual(program.blocks[0].weeklyTemplates.count, 5)
        XCTAssertEqual(
            program.blocks[0].weeklyTemplates.filter { $0.slots.allSatisfy { $0.modality == .cardio } }.count,
            2
        )
    }

    func testAdvancedBuilderRollingRotationIsPreservedWithDedicatedCardio() {
        var input = DynamicProgramGenerationRequest.simpleDefault().splitInput
        input.splitPreference = CoachSplitPick.pushPullLegs.rawValue
        input.sessionsPerWeek = 4
        input.variationMode = SplitBuilderVariationMode.balanced.rawValue
        input.desiredWorkoutRotationLength = nil
        input.cardioPreference = CardioProgramPreference.dedicatedDays.rawValue
        input.cardioDedicatedDayCount = 2
        let request = DynamicProgramGenerationRequest(
            splitInput: input,
            programName: "Rolling PPL",
            isPeriodized: false,
            blockSpecs: [
                DynamicBlockGenerationSpec(title: "Block 1", focus: BlockFocus(kind: .general, emphasisLabel: ""))
            ]
        )
        let library = StrengthExerciseSeed.allExercises() + CardioExerciseSeed.allExercises()
        let proposal = DynamicProgramMapper.localWorkoutSplitProposal(from: request.splitInput, library: library)
        XCTAssertEqual(proposal.workouts.count, 6)
        let program = DynamicProgramMapper.singleBlock(from: proposal, request: request, library: library)
        XCTAssertGreaterThan(program.blocks[0].weeklyTemplates.count, program.defaultSessionsPerWeek)
        XCTAssertEqual(
            RotationScheduleLabel.cadencePhrase(
                templateCount: program.blocks[0].weeklyTemplates.count,
                sessionsPerWeek: program.defaultSessionsPerWeek
            ),
            "Rolling \(program.blocks[0].weeklyTemplates.count)-workout rotation · 4 days/week"
        )
    }

    func testUserOverrideWinsOverRecommendation() {
        let intake = CoachIntakeSnapshot(
            primaryGoal: CoachGoalPick.buildMuscle.rawValue,
            experienceLevel: CoachExperiencePick.intermediate.rawValue,
            sessionsPerWeek: 4
        )
        var blueprint = CoachRecommendationEngine.buildBlueprint(from: intake)
        let change = CoachRecommendationEngine.applyRecommendationChange(
            to: &blueprint,
            topic: .split,
            newValue: CoachSplitPick.pushPullLegs.rawValue
        )

        XCTAssertNotNil(change)
        XCTAssertEqual(blueprint.splitPreference, CoachSplitPick.pushPullLegs.rawValue)
        XCTAssertEqual(blueprint.recommendation(for: .split)?.finalValue, CoachSplitPick.pushPullLegs.rawValue)
        XCTAssertTrue(blueprint.recommendation(for: .split)?.userChangedFromRecommendation ?? false)
    }

    func testRederiveUpdatesUnlockedButKeepsLocked() {
        var intake = CoachIntakeSnapshot(
            primaryGoal: CoachGoalPick.buildMuscle.rawValue,
            experienceLevel: CoachExperiencePick.intermediate.rawValue,
            sessionsPerWeek: 5
        )
        var blueprint = CoachRecommendationEngine.buildBlueprint(from: intake)
        XCTAssertEqual(blueprint.splitPreference, CoachSplitPick.broSplit.rawValue)

        _ = CoachRecommendationEngine.applyRecommendationChange(
            to: &blueprint,
            topic: .programName,
            newValue: "Custom Name"
        )

        intake.sessionsPerWeek = 4
        let updates = CoachRecommendationEngine.rederive(blueprint: &blueprint, intake: intake)

        XCTAssertEqual(blueprint.programName, "Custom Name")
        XCTAssertTrue(blueprint.recommendation(for: .programName)?.userChangedFromRecommendation ?? false)
        XCTAssertEqual(blueprint.splitPreference, CoachSplitPick.upperLower.rawValue)
        XCTAssertTrue(updates.contains(where: { $0.topic == .split }))
    }

    func testApplyScheduleChangeClampsSessions() {
        let intake = CoachIntakeSnapshot(
            primaryGoal: CoachGoalPick.general.rawValue,
            experienceLevel: CoachExperiencePick.intermediate.rawValue,
            sessionsPerWeek: 4,
            preferredWeekdays: [1, 2, 3, 4]
        )
        var blueprint = CoachRecommendationEngine.buildBlueprint(from: intake)
        CoachRecommendationEngine.applyScheduleChange(to: &blueprint, sessions: 4, weekdays: [1, 2])
        XCTAssertEqual(blueprint.sessionsPerWeek, 2)
        XCTAssertEqual(blueprint.preferredWeekdays, [1, 2])
    }

    func testConfirmationDiffReflectsBeforeAndAfter() {
        let intake = CoachIntakeSnapshot(
            primaryGoal: CoachGoalPick.buildMuscle.rawValue,
            experienceLevel: CoachExperiencePick.intermediate.rawValue,
            sessionsPerWeek: 4
        )
        var blueprint = CoachRecommendationEngine.buildBlueprint(from: intake)
        // Muscle defaults to 12 weeks — pick a different length so the change is non-nil.
        let target = CoachProgramLengthPick.eight
        XCTAssertNotEqual(blueprint.totalWeeks, target.rawValue)

        let change = CoachRecommendationEngine.applyRecommendationChange(
            to: &blueprint,
            topic: .programLength,
            newValue: target.label
        )

        XCTAssertNotNil(change)
        XCTAssertEqual(blueprint.totalWeeks, target.rawValue)
        XCTAssertTrue(change?.diffDescription.contains("Program length") ?? false)
    }

    func testCardioDedicatedDaysAreInferredNotRequiredFromUser() {
        let intake = CoachIntakeSnapshot(
            primaryGoal: CoachGoalPick.fatLoss.rawValue,
            experienceLevel: CoachExperiencePick.intermediate.rawValue,
            sessionsPerWeek: 4
        )
        let blueprint = CoachRecommendationEngine.buildBlueprint(from: intake)

        XCTAssertNotNil(blueprint.recommendation(for: .cardio))
        if blueprint.cardioConfiguration.preference.includesDedicatedCardioDays {
            XCTAssertGreaterThanOrEqual(blueprint.cardioConfiguration.dedicatedDayCount, 1)
        }
    }

    func testCardioConfigurationMapsIntoRequest() {
        let intake = CoachIntakeSnapshot(
            primaryGoal: CoachGoalPick.fatLoss.rawValue,
            experienceLevel: CoachExperiencePick.intermediate.rawValue,
            sessionsPerWeek: 4
        )
        let blueprint = CoachRecommendationEngine.buildBlueprint(from: intake)
        let request = blueprint.toGenerationRequest()

        XCTAssertEqual(
            CardioProgramPreference.fromStored(request.splitInput.cardioPreference),
            blueprint.cardioConfiguration.preference
        )
        XCTAssertEqual(
            CardioProgramGoal.fromStored(request.splitInput.cardioGoal),
            blueprint.cardioConfiguration.goal
        )
    }

    func testNoAIEngineProducesCompleteBlueprint() {
        let intake = CoachIntakeSnapshot(
            primaryGoal: CoachGoalPick.general.rawValue,
            experienceLevel: CoachExperiencePick.beginner.rawValue,
            sessionsPerWeek: 3
        )
        let blueprint = CoachRecommendationEngine.buildBlueprint(from: intake)

        XCTAssertFalse(blueprint.recommendations.isEmpty)
        XCTAssertFalse(blueprint.programName.isEmpty)
        XCTAssertFalse(blueprint.blockSpecs.isEmpty)
        let request = blueprint.toGenerationRequest()
        XCTAssertGreaterThan(request.splitInput.sessionsPerWeek, 0)
        XCTAssertFalse(request.splitInput.goalProgrammingDirective.isEmpty)
    }

    func testSavedSplitUsedOnlyWhenCompatible() {
        let intake = CoachIntakeSnapshot(
            primaryGoal: CoachGoalPick.strength.rawValue,
            experienceLevel: CoachExperiencePick.intermediate.rawValue,
            sessionsPerWeek: 4,
            savedSplitPreference: CoachSplitPick.upperLower.rawValue
        )
        let blueprint = CoachRecommendationEngine.buildBlueprint(from: intake)
        XCTAssertTrue(blueprint.usedSavedSplitPreference)
        XCTAssertEqual(blueprint.splitPreference, CoachSplitPick.upperLower.rawValue)
    }

    func testNormalizedWarningDedupeCollapsesNearDuplicates() {
        let merged = CoachRecommendationEngine.mergeWarnings(
            local: ["Keep at least one rest day between hard sessions."],
            extras: [
                "Keep at least one rest day between hard sessions!",
                "  Keep at least one rest day between hard sessions.  ",
                "Brand new caution about equipment access.",
            ]
        )
        XCTAssertEqual(merged.count, 2)
        XCTAssertEqual(merged[0], "Keep at least one rest day between hard sessions.")
        XCTAssertEqual(merged[1], "Brand new caution about equipment access.")
    }

    func testRecomputeDropsStaleLocalWarningButKeepsAINote() {
        var intake = CoachIntakeSnapshot(
            primaryGoal: CoachGoalPick.general.rawValue,
            experienceLevel: CoachExperiencePick.beginner.rawValue,
            sessionsPerWeek: 5,
            preferredWeekdays: [1, 2, 3, 4, 5]
        )
        var blueprint = CoachRecommendationEngine.buildBlueprint(from: intake)
        blueprint.aiWarnings = ["Watch your shoulder on overhead pressing."]
        CoachRecommendationEngine.recomputeWarnings(blueprint: &blueprint, intake: intake)
        XCTAssertTrue(
            blueprint.warnings.contains { $0.lowercased().contains("a lot for a beginner") },
            "Expected the beginner volume warning to seed the test"
        )

        // Scaling back to 3 days means the beginner volume warning no longer applies.
        intake.sessionsPerWeek = 3
        blueprint.sessionsPerWeek = 3
        CoachRecommendationEngine.recomputeWarnings(blueprint: &blueprint, intake: intake)

        XCTAssertFalse(
            blueprint.warnings.contains { $0.lowercased().contains("a lot for a beginner") },
            "Obsolete local warnings must not survive a recompute"
        )
        XCTAssertTrue(blueprint.warnings.contains("Watch your shoulder on overhead pressing."))
    }

    func testTopicResolvePrefersLongestMatch() {
        XCTAssertEqual(CoachRecommendationTopic.resolve(from: "notes on program length"), .programLength)
        XCTAssertEqual(CoachRecommendationTopic.resolve(from: "thoughts on the training split"), .split)
    }

    func testTopicResolveAcceptsCardioPlanAlias() {
        XCTAssertEqual(CoachRecommendationTopic.resolve(from: "Cardio plan"), .cardio)
        XCTAssertEqual(CoachRecommendationTopic.resolve(from: "cardio"), .cardio)
        XCTAssertEqual(CoachRecommendationTopic.resolve(from: "Training phases"), .periodization)
        XCTAssertEqual(
            CoachRecommendationExplanation(topic: "Cardio plan", rationale: "Why", tradeoffs: []).resolvedTopic,
            .cardio
        )
    }
}

final class CoachConversationSkipHandlingTests: XCTestCase {
    private var retainedContainer: ModelContainer?
    private var retainedDataManager: DataManager?

    func testSkipDetectionUsesTrimmedLowercasedPrefix() {
        XCTAssertTrue(CoachIntakeAnswer.isSkip("Skip — use your best judgment"))
        XCTAssertTrue(CoachIntakeAnswer.isSkip("Skip — no specific focus"))
        XCTAssertTrue(CoachIntakeAnswer.isSkip("  SKIP later  "))
        XCTAssertTrue(CoachIntakeAnswer.isSkip("skip"))
        XCTAssertFalse(CoachIntakeAnswer.isSkip("Bench focus"))
        XCTAssertFalse(CoachIntakeAnswer.isSkip("I don't want to skip cardio"))
        XCTAssertFalse(CoachIntakeAnswer.isSkip(""))
    }

    func testSkippedGoalFollowUpRepliesAreGoalSpecific() {
        XCTAssertEqual(
            CoachIntakeAnswer.skippedGoalFollowUpReply(
                primaryGoal: CoachGoalPick.fatLoss.rawValue,
                experienceLevel: CoachExperiencePick.intermediate.rawValue
            ),
            "Got it — I'll balance cardio around your lifting and schedule."
        )
        XCTAssertEqual(
            CoachIntakeAnswer.skippedGoalFollowUpReply(
                primaryGoal: CoachGoalPick.strength.rawValue,
                experienceLevel: CoachExperiencePick.intermediate.rawValue
            ),
            "Got it — I'll balance the big lifts around your schedule."
        )
        XCTAssertEqual(
            CoachIntakeAnswer.skippedGoalFollowUpReply(
                primaryGoal: CoachGoalPick.performance.rawValue,
                experienceLevel: CoachExperiencePick.intermediate.rawValue
            ),
            "Got it — I'll build a balanced athletic plan around your goal and schedule."
        )
        XCTAssertEqual(
            CoachIntakeAnswer.skippedGoalFollowUpReply(
                primaryGoal: CoachGoalPick.general.rawValue,
                experienceLevel: CoachExperiencePick.beginner.rawValue
            ),
            "Got it — I'll balance the split around your goal and schedule."
        )
    }

    func testSummaryChipHidesSkippedGoalFollowUpOnly() {
        XCTAssertTrue(
            CoachIntakeAnswer.shouldHideSummaryChip(
                topic: .goalFollowUp,
                value: CoachIntakeAnswer.coachChoiceSentinel
            )
        )
        XCTAssertTrue(
            CoachIntakeAnswer.shouldHideSummaryChip(
                topic: .goalFollowUp,
                value: "Skip — use your best judgment"
            )
        )
        XCTAssertFalse(
            CoachIntakeAnswer.shouldHideSummaryChip(topic: .goalFollowUp, value: "Bench focus")
        )
        XCTAssertFalse(
            CoachIntakeAnswer.shouldHideSummaryChip(topic: .goal, value: "Skip — use your best judgment")
        )
    }

    @MainActor
    func testFatLossSkipUsesCoachChoiceAndGoalSpecificReply() throws {
        let vm = try makeBootstrappedCoach()
        vm.submitQuickReply(CoachGoalPick.fatLoss.rawValue)
        XCTAssertEqual(vm.pendingIntakeTopic, .goalFollowUp)

        let skip = "Skip — use your best judgment"
        vm.submitQuickReply(skip)

        XCTAssertTrue(trainerMessages(in: vm).contains("Got it — I'll balance cardio around your lifting and schedule."))
        XCTAssertFalse(trainerMessages(in: vm).contains { $0.contains("I'll prioritize that") })
        XCTAssertTrue(userReplies(in: vm).contains(skip))
        XCTAssertEqual(vm.answeredValue(for: .goalFollowUp), CoachIntakeAnswer.coachChoiceSentinel)
        XCTAssertNil(vm.answeredSummaryChipValue(for: .goalFollowUp))
        XCTAssertTrue(vm.answeredTopics.contains(.goalFollowUp))
        XCTAssertTrue(vm.intake.priorityMusclesOrLiftsNotes.isEmpty)
        XCTAssertNil(vm.intake.cardioFollowUpPreference)
        XCTAssertFalse((vm.answeredValue(for: .goalFollowUp) ?? "").localizedCaseInsensitiveContains("skip"))
    }

    @MainActor
    func testStrengthAndPerformanceSkipUseGoalSpecificReplies() throws {
        try assertSkipReply(
            goal: CoachGoalPick.strength.rawValue,
            skip: "Skip — no specific focus",
            expected: "Got it — I'll balance the big lifts around your schedule."
        )
        try assertSkipReply(
            goal: CoachGoalPick.performance.rawValue,
            skip: "Skip — no specific focus",
            expected: "Got it — I'll build a balanced athletic plan around your goal and schedule."
        )
    }

    @MainActor
    func testNonSkipFollowUpKeepsNotedReplyAndFocusChip() throws {
        let vm = try makeBootstrappedCoach()
        vm.submitQuickReply(CoachGoalPick.strength.rawValue)
        vm.submitQuickReply("Bench focus")

        XCTAssertTrue(trainerMessages(in: vm).contains(CoachIntakeAnswer.notedGoalFollowUpReply))
        XCTAssertEqual(vm.answeredValue(for: .goalFollowUp), "Bench focus")
        XCTAssertEqual(vm.answeredSummaryChipValue(for: .goalFollowUp), "Bench focus")
        XCTAssertEqual(vm.intake.priorityMusclesOrLiftsNotes, "Bench focus")
    }

    @MainActor
    func testRevisitingGoalClearsCoachChoiceSentinelWithoutChangingStepTotal() throws {
        let vm = try makeBootstrappedCoach()
        vm.submitQuickReply(CoachGoalPick.fatLoss.rawValue)
        let totalAfterGoal = vm.intakeStepTotal
        vm.submitQuickReply("Skip — use your best judgment")
        XCTAssertEqual(vm.answeredValue(for: .goalFollowUp), CoachIntakeAnswer.coachChoiceSentinel)
        XCTAssertEqual(vm.intakeStepTotal, totalAfterGoal)

        vm.revisitIntakeTopic(.goal)

        XCTAssertNil(vm.answeredValue(for: .goalFollowUp))
        XCTAssertNil(vm.answeredSummaryChipValue(for: .goalFollowUp))
        XCTAssertFalse(vm.answeredTopics.contains(.goalFollowUp))
        XCTAssertEqual(vm.pendingIntakeTopic, .goal)
        XCTAssertEqual(vm.intakeStepTotal, totalAfterGoal)
        XCTAssertTrue(vm.intake.priorityMusclesOrLiftsNotes.isEmpty)
        XCTAssertNil(vm.intake.cardioFollowUpPreference)
    }

    @MainActor
    private func assertSkipReply(goal: String, skip: String, expected: String) throws {
        let vm = try makeBootstrappedCoach()
        vm.submitQuickReply(goal)
        vm.submitQuickReply(skip)
        XCTAssertTrue(trainerMessages(in: vm).contains(expected))
        XCTAssertEqual(vm.answeredValue(for: .goalFollowUp), CoachIntakeAnswer.coachChoiceSentinel)
        XCTAssertNil(vm.answeredSummaryChipValue(for: .goalFollowUp))
        XCTAssertTrue(vm.intake.priorityMusclesOrLiftsNotes.isEmpty)
    }

    @MainActor
    private func makeBootstrappedCoach() throws -> CoachConversationViewModel {
        SplitBuilderPreferencesStore.save(.default)
        let container = try DataManagerTestSupport.inMemoryContainer()
        let dataManager = DataManagerTestSupport.makeManager(container: container)
        retainedContainer = container
        retainedDataManager = dataManager
        let vm = CoachConversationViewModel(builderViewModel: DynamicProgramBuilderViewModel())
        vm.bootstrap(dataManager: dataManager)
        return vm
    }

    @MainActor
    private func trainerMessages(in vm: CoachConversationViewModel) -> [String] {
        vm.messages.compactMap { message in
            if case .trainerText(let text) = message.kind { return text }
            return nil
        }
    }

    @MainActor
    private func userReplies(in vm: CoachConversationViewModel) -> [String] {
        vm.messages.compactMap { message in
            if case .userReply(let text) = message.kind { return text }
            return nil
        }
    }
}

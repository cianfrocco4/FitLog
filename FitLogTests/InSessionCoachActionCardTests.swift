//
//  InSessionCoachActionCardTests.swift
//  FitLogTests
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite
struct InSessionCoachActionParserTests {
    @Test func parsesSwapAdjustAndWarmupBlocksAndKeepsProseClean() {
        let swap = InSessionCoachActionParser.parse(
            """
            Dumbbells are open.

            ```json
            {"schemaVersion":1,"reply":"Dumbbells are open.","inSessionAction":{"type":"swap_exercise","exerciseName":"Dumbbell Bench Press"}}
            ```
            """
        )
        #expect(swap.displayText == "Dumbbells are open.")
        #expect(swap.payload?.kind == .swapExercise)
        #expect(swap.payload?.exerciseName == "Dumbbell Bench Press")
        #expect(!swap.displayText.contains("inSessionAction"))
        #expect(!swap.displayText.contains("```"))

        let adjust = InSessionCoachActionParser.parse(
            """
            {"schemaVersion":1,"reply":"Nudge the next sets up.","inSessionAction":{"type":"adjust_target","targetWeight":175,"targetReps":8,"unit":"lb"}}
            """
        )
        #expect(adjust.displayText == "Nudge the next sets up.")
        #expect(adjust.payload?.kind == .adjustTarget)
        #expect(adjust.payload?.targetWeight == 175)
        #expect(adjust.payload?.targetReps == 8)

        let warmups = InSessionCoachActionParser.parse(
            """
            Ramp in first.
            ```json
            {"schemaVersion":1,"reply":"Ramp in first.","inSessionAction":{"type":"add_warmup_sets","warmupCount":2,"warmupSets":[{"weight":95,"reps":8},{"weight":135,"reps":5}]}}
            ```
            """
        )
        #expect(warmups.displayText == "Ramp in first.")
        #expect(warmups.payload?.kind == .addWarmupSets)
        #expect(warmups.payload?.warmupSets.count == 2)
        #expect(warmups.payload?.warmupSets.first?.weight == 95)
    }

    @Test func mapsV13SwapAndAdjustmentKinds() {
        let toId = UUID()
        let raw = """
        ```json
        {"schemaVersion":1,"reply":"Swap it.","actions":[{"kind":"swap_exercise","title":"Swap","payload":{"toExerciseId":"\(toId.uuidString)","toExerciseName":"Dumbbell Bench Press"}}]}
        ```
        """
        let parsed = InSessionCoachActionParser.parse(raw)
        #expect(parsed.payload?.kind == .swapExercise)
        #expect(parsed.payload?.exerciseId == toId)
        #expect(parsed.displayText == "Swap it.")
    }

    @Test func targetWeightLbWinsWhenDisplayWeightIsAlsoPresent() {
        let parsed = InSessionCoachActionParser.parse(
            """
            {"reply":"Hold 175.","inSessionAction":{"type":"adjust_target","targetWeightLb":175,"targetWeight":175,"targetReps":8}}
            """
        )
        #expect(parsed.payload?.weightIsStoredPounds == true)
        #expect(parsed.payload?.targetWeight == 175)
    }
}

@Suite
struct InSessionCoachActionValidatorTests {
    private let bench = Exercise(
        id: UUID(),
        name: "Barbell Bench Press",
        description: "Press",
        targetedMuscles: [.chest]
    )
    private let dumbbellBench = Exercise(
        id: UUID(),
        name: "Dumbbell Bench Press",
        description: "Flat dumbbell press",
        targetedMuscles: [.chest]
    )

    private var catalog: [Exercise] { [bench, dumbbellBench] }

    private var context: InSessionCoachLiveContext {
        InSessionCoachLiveContext(
            exerciseIndex: 0,
            exerciseId: bench.id,
            exerciseName: bench.name,
            equipmentLabel: "barbell",
            displayUnit: .pounds,
            remainingSetCount: 3,
            recommendedSets: 3,
            workingSetCount: 0,
            currentTargetWeightLb: 185,
            currentTargetReps: 8,
            recommendedReps: "8"
        )
    }

    @Test func acceptsCatalogSwapByCaseInsensitiveName() {
        let payload = InSessionCoachActionPayload(
            kind: .swapExercise,
            exerciseName: "dumbbell bench press"
        )
        let action = InSessionCoachActionValidator.validate(
            payload: payload,
            catalog: catalog,
            context: context,
            currentExercise: bench
        )
        #expect(action?.swapExercise?.id == dumbbellBench.id)
        #expect(action?.summary.contains("Dumbbell Bench Press") == true)
    }

    @Test func rejectsSwapOntoExerciseAlreadyInTheSession() {
        var occupiedContext = context
        occupiedContext.occupiedExerciseIds = [dumbbellBench.id]
        let action = InSessionCoachActionValidator.validate(
            payload: InSessionCoachActionPayload(
                kind: .swapExercise,
                exerciseName: "Dumbbell Bench Press"
            ),
            catalog: catalog,
            context: occupiedContext,
            currentExercise: bench
        )
        #expect(action == nil)
    }

    @Test func unknownExerciseMalformedJSONAndOutOfRangeFallBackToPlainText() {
        let unknown = InSessionCoachActionValidator.ingest(
            raw: """
            Try this instead.
            ```json
            {"reply":"Try this instead.","inSessionAction":{"type":"swap_exercise","exerciseName":"Hallucinated Press 9000"}}
            ```
            """,
            catalog: catalog,
            context: context,
            currentExercise: bench
        )
        #expect(unknown.action == nil)
        #expect(unknown.displayText == "Try this instead.")
        #expect(!unknown.displayText.contains("{"))

        let malformed = InSessionCoachActionValidator.ingest(
            raw: "Keep the bar path tight. ```json {\"inSessionAction\": ",
            catalog: catalog,
            context: context,
            currentExercise: bench
        )
        #expect(malformed.action == nil)
        #expect(malformed.displayText.contains("Keep the bar path tight."))
        #expect(!malformed.displayText.contains("```json"))

        let badReps = InSessionCoachActionValidator.validate(
            payload: InSessionCoachActionPayload(kind: .adjustTarget, targetWeight: 175, targetReps: 0, unit: "lb"),
            catalog: catalog,
            context: context,
            currentExercise: bench
        )
        #expect(badReps == nil)

        let badWeight = InSessionCoachActionValidator.validate(
            payload: InSessionCoachActionPayload(kind: .adjustTarget, targetWeight: 9000, targetReps: 8, unit: "lb"),
            catalog: catalog,
            context: context,
            currentExercise: bench
        )
        #expect(badWeight == nil)

        let badWarmups = InSessionCoachActionValidator.validate(
            payload: InSessionCoachActionPayload(kind: .addWarmupSets, warmupCount: 0),
            catalog: catalog,
            context: context,
            currentExercise: bench
        )
        #expect(badWarmups == nil)

        let invalidWarmupSets = InSessionCoachActionValidator.ingest(
            raw: """
            Ramp in first.
            ```json
            {"reply":"Ramp in first.","inSessionAction":{"type":"add_warmup_sets","warmupCount":2,"warmupSets":[{"weight":"heavy","reps":0},{"reps":8}]}}
            ```
            """,
            catalog: catalog,
            context: context,
            currentExercise: bench
        )
        #expect(invalidWarmupSets.action == nil)
        #expect(invalidWarmupSets.displayText == "Ramp in first.")

        let emptyWarmupList = InSessionCoachActionValidator.ingest(
            raw: """
            Ramp in first.
            ```json
            {"reply":"Ramp in first.","inSessionAction":{"type":"add_warmup_sets","warmupCount":2,"warmupSets":[]}}
            ```
            """,
            catalog: catalog,
            context: context,
            currentExercise: bench
        )
        #expect(emptyWarmupList.action?.kind == .addWarmupSets)
        #expect(emptyWarmupList.action?.warmupSets.count == 2)

        let nullWarmupList = InSessionCoachActionValidator.ingest(
            raw: """
            Ramp in first.
            ```json
            {"reply":"Ramp in first.","inSessionAction":{"type":"add_warmup_sets","warmupCount":2,"warmupSets":null,"sets":[{"weight":95,"reps":8},{"weight":135,"reps":5}]}}
            ```
            """,
            catalog: catalog,
            context: context,
            currentExercise: bench
        )
        #expect(nullWarmupList.action?.warmupSets.map(\.weightLb) == [95, 135])

        let plain = InSessionCoachActionValidator.ingest(
            raw: "Brace before you press.",
            catalog: catalog,
            context: context,
            currentExercise: bench
        )
        #expect(plain.action == nil)
        #expect(plain.displayText == "Brace before you press.")
    }

    @Test func storedPoundTargetIsNotReconvertedForKilogramDisplay() {
        var kgContext = context
        kgContext.displayUnit = .kilograms
        let action = InSessionCoachActionValidator.validate(
            payload: InSessionCoachActionPayload(
                kind: .adjustTarget,
                targetWeight: 175,
                targetReps: 8,
                weightIsStoredPounds: true
            ),
            catalog: catalog,
            context: kgContext,
            currentExercise: bench
        )
        #expect(action?.targetWeightLb == 175)
    }

    @Test func kilogramTargetStillConvertsThroughKilogramIncrements() {
        var kgContext = context
        kgContext.displayUnit = .kilograms
        let action = InSessionCoachActionValidator.validate(
            payload: InSessionCoachActionPayload(
                kind: .adjustTarget,
                targetWeight: 80,
                targetReps: 8,
                unit: "kg",
                weightIsStoredPounds: false
            ),
            catalog: catalog,
            context: kgContext,
            currentExercise: bench
        )
        let stored = WeightStoreConversion.storedPounds(displayValue: 80, unit: .kilograms)
        let snapped = InSessionCoachActionValidator.snap(stored, exercise: bench, unit: .kilograms)
        #expect(action?.targetWeightLb == snapped)
        #expect(action?.targetWeightLb != 175)
    }

    @Test func displayTargetSnapsOnTheUsersDisplayUnit() {
        let action = InSessionCoachActionValidator.validate(
            payload: InSessionCoachActionPayload(
                kind: .adjustTarget,
                targetWeight: 80,
                targetReps: 8,
                unit: "kg",
                weightIsStoredPounds: false
            ),
            catalog: catalog,
            context: context,
            currentExercise: bench
        )
        let stored = WeightStoreConversion.storedPounds(displayValue: 80, unit: .kilograms)
        let snappedOnDisplayUnit = InSessionCoachActionValidator.snap(stored, exercise: bench, unit: .pounds)
        #expect(action?.targetWeightLb == snappedOnDisplayUnit)
    }
}

@Suite
struct InSessionCoachPromptChipTests {
    @Test func generatesThreeChipsAnchoredToActiveExercise() {
        let context = InSessionCoachLiveContext(
            exerciseIndex: 0,
            exerciseId: UUID(),
            exerciseName: "Barbell Bench Press",
            equipmentLabel: "barbell",
            displayUnit: .pounds,
            remainingSetCount: 2,
            recommendedSets: 3,
            workingSetCount: 1,
            currentTargetWeightLb: 185,
            currentTargetReps: 8,
            recommendedReps: "8"
        )
        let chips = InSessionCoachPromptChipGenerator.chips(for: context)
        #expect(chips.count == 3)
        #expect(chips.map(\.title) == [
            "Equipment taken — swap",
            "Push next set?",
            "Add warm-up sets"
        ])
        #expect(chips.allSatisfy { $0.prompt.contains("Barbell Bench Press") })
    }
}

@Suite
struct InSessionCoachActionCardContrastTests {
    @Test func actionCardAndApplyCTAMeetContrastInLightAndDark() {
        let floor = InSessionCoachActionCardContrast.minimumContrastRatio
        #expect(floor == 4.5)
        #expect(InSessionCoachActionCardContrast.cardTextContrast(isLight: true) >= floor)
        #expect(InSessionCoachActionCardContrast.cardTextContrast(isLight: false) >= floor)
        #expect(InSessionCoachActionCardContrast.applyCTAContrast(isLight: true) >= floor)
        #expect(InSessionCoachActionCardContrast.applyCTAContrast(isLight: false) >= floor)
        #expect(InSessionCoachActionCardContrast.appliedLabelContrast(isLight: true) >= floor)
        #expect(InSessionCoachActionCardContrast.appliedLabelContrast(isLight: false) >= floor)
        #expect(InSessionCoachActionCardContrast.impactLineContrast(isLight: true) >= floor)
        #expect(InSessionCoachActionCardContrast.impactLineContrast(isLight: false) >= floor)
    }
}

private struct InSessionCoachTestSendError: Error {}

@Suite @MainActor
struct InSessionCoachApplyAndMutationTests {
    @Test func applyIsIdempotentForTheSameMessage() throws {
        let fixture = try makeFixture()
        fixture.vm.currentSession = fixture.session
        let viewModel = InSessionCoachViewModel()
        let context = try #require(
            fixture.vm.inSessionCoachLiveContext(exerciseIndex: 0, displayUnit: .pounds)
        )
        viewModel.refresh(context: context, catalog: fixture.catalog)
        viewModel.ingestAssistantReply(
            """
            Add a short ramp.
            ```json
            {"reply":"Add a short ramp.","inSessionAction":{"type":"add_warmup_sets","warmupCount":2}}
            ```
            """,
            context: context
        )
        let message = try #require(viewModel.messages.last)
        #expect(message.action?.kind == .addWarmupSets)

        let first = viewModel.apply(messageId: message.id) { action in
            fixture.vm.applyInSessionCoachAction(action, exerciseIndex: 0)
        }
        let warmupCount = fixture.vm.currentSession?.exerciseLogs[0].warmupSetCount ?? 0
        #expect(first)
        #expect(warmupCount == 2)
        #expect(viewModel.isApplied(messageId: message.id))

        let second = viewModel.apply(messageId: message.id) { action in
            fixture.vm.applyInSessionCoachAction(action, exerciseIndex: 0)
        }
        #expect(!second)
        #expect(fixture.vm.currentSession?.exerciseLogs[0].warmupSetCount == warmupCount)
    }

    @Test func swapPreservesRemainingSetCount() throws {
        let fixture = try makeFixture()
        fixture.vm.currentSession = fixture.session
        #expect(fixture.vm.logSet(exerciseIndex: 0, weight: 185, reps: 8, restTime: 90))
        let remainingBefore = InSessionCoachSessionMutator.remainingSetCount(
            for: try #require(fixture.vm.currentSession?.exerciseLogs[0])
        )
        #expect(remainingBefore == 2)

        let action = InSessionCoachValidatedAction(
            kind: .swapExercise,
            summary: "Swap to Dumbbell Bench Press · 2×8",
            swapExercise: fixture.dumbbellBench,
            remainingSetCount: remainingBefore,
            targetReps: 8
        )
        #expect(fixture.vm.applyInSessionCoachAction(action, exerciseIndex: 0, allowClearingLoggedSets: true))

        let log = try #require(fixture.vm.currentSession?.exerciseLogs[0])
        #expect(log.workoutExercise.exerciseId == fixture.dumbbellBench.id)
        #expect(log.loggedSets.isEmpty)
        #expect(InSessionCoachSessionMutator.remainingSetCount(for: log) == remainingBefore)
        #expect(log.workoutExercise.recommendedSets == remainingBefore)
    }

    @Test func swapRefusesToClearLoggedSetsWithoutConfirmation() throws {
        let fixture = try makeFixture()
        fixture.vm.currentSession = fixture.session
        #expect(fixture.vm.logSet(exerciseIndex: 0, weight: 185, reps: 8, restTime: 0))
        let logged = try #require(fixture.vm.currentSession?.exerciseLogs[0].loggedSets)
        let viewModel = InSessionCoachViewModel()
        let context = try #require(fixture.vm.inSessionCoachLiveContext(exerciseIndex: 0, displayUnit: .pounds))
        viewModel.refresh(context: context, catalog: fixture.catalog)
        viewModel.ingestAssistantReply(
            """
            Dumbbells are open.
            ```json
            {"reply":"Dumbbells are open.","inSessionAction":{"type":"swap_exercise","exerciseName":"Dumbbell Bench Press"}}
            ```
            """,
            context: context
        )
        let message = try #require(viewModel.messages.last)
        let refused = viewModel.apply(messageId: message.id) { action in
            fixture.vm.applyInSessionCoachAction(action, exerciseIndex: 0, allowClearingLoggedSets: false)
        }
        let log = try #require(fixture.vm.currentSession?.exerciseLogs[0])
        #expect(!refused)
        #expect(!viewModel.isApplied(messageId: message.id))
        #expect(log.workoutExercise.exerciseId == fixture.bench.id)
        #expect(log.loggedSets.map(\.id) == logged.map(\.id))
        #expect(log.loggedSets.map(\.weight) == logged.map(\.weight))
    }

    @Test func confirmedSwapClearsLoggedSetsAndPreservesRemainingCount() throws {
        let fixture = try makeFixture()
        fixture.vm.currentSession = fixture.session
        #expect(fixture.vm.logSet(exerciseIndex: 0, weight: 185, reps: 8, restTime: 0))
        let remainingBefore = InSessionCoachSessionMutator.remainingSetCount(
            for: try #require(fixture.vm.currentSession?.exerciseLogs[0])
        )
        let action = InSessionCoachValidatedAction(
            kind: .swapExercise,
            summary: "Swap to Dumbbell Bench Press · 2×8",
            swapExercise: fixture.dumbbellBench,
            remainingSetCount: remainingBefore,
            targetReps: 8
        )
        #expect(fixture.vm.applyInSessionCoachAction(action, exerciseIndex: 0, allowClearingLoggedSets: true))
        let log = try #require(fixture.vm.currentSession?.exerciseLogs[0])
        #expect(log.workoutExercise.exerciseId == fixture.dumbbellBench.id)
        #expect(log.loggedSets.isEmpty)
        #expect(InSessionCoachSessionMutator.remainingSetCount(for: log) == remainingBefore)
    }

    @Test func swapWithNoLoggedSetsAppliesWithoutClearingPermission() throws {
        let fixture = try makeFixture()
        fixture.vm.currentSession = fixture.session
        let action = InSessionCoachValidatedAction(
            kind: .swapExercise,
            summary: "Swap to Dumbbell Bench Press · 3×8",
            swapExercise: fixture.dumbbellBench,
            remainingSetCount: 3,
            targetReps: 8
        )
        #expect(fixture.vm.currentSession?.exerciseLogs[0].loggedSets.isEmpty == true)
        #expect(fixture.vm.applyInSessionCoachAction(action, exerciseIndex: 0, allowClearingLoggedSets: false))
        let log = try #require(fixture.vm.currentSession?.exerciseLogs[0])
        #expect(log.workoutExercise.exerciseId == fixture.dumbbellBench.id)
        #expect(log.loggedSets.isEmpty)
    }

    @Test func adjustTargetUpdatesUpcomingPrefillWithoutChangingLoggedSetsOrRest() throws {
        let fixture = try makeFixture()
        fixture.vm.currentSession = fixture.session
        #expect(fixture.vm.logSet(exerciseIndex: 0, weight: 185, reps: 8, restTime: 90))
        let logged = try #require(fixture.vm.currentSession?.exerciseLogs[0].loggedSets)
        let restEnds = fixture.vm.restEndsAt
        #expect(fixture.vm.isRestCountdownActive)

        let action = InSessionCoachValidatedAction(
            kind: .adjustTarget,
            summary: "Adjust remaining sets to 175 lb × 8",
            remainingSetCount: 2,
            targetWeightLb: 175,
            targetReps: 8
        )
        #expect(fixture.vm.applyInSessionCoachAction(action, exerciseIndex: 0))

        let log = try #require(fixture.vm.currentSession?.exerciseLogs[0])
        #expect(log.loggedSets.map(\.id) == logged.map(\.id))
        #expect(log.loggedSets.map(\.weight) == logged.map(\.weight))
        #expect(log.prefilledSetForUpcomingLog()?.weight == 175)
        #expect(log.prefilledSetForUpcomingLog()?.reps == 8)
        #expect(fixture.vm.restEndsAt == restEnds)
        #expect(fixture.vm.isRestCountdownActive)
    }

    @Test func addWarmupSetsInsertsExpectedWarmups() throws {
        let fixture = try makeFixture()
        fixture.vm.currentSession = fixture.session
        let sets = [
            WarmupSetPrescription(weightLb: 95, reps: 8),
            WarmupSetPrescription(weightLb: 135, reps: 5)
        ]
        let action = InSessionCoachValidatedAction(
            kind: .addWarmupSets,
            summary: "Add 2 warm-up sets · 95 lb, 135 lb",
            warmupSets: sets
        )
        #expect(fixture.vm.applyInSessionCoachAction(action, exerciseIndex: 0))
        let log = try #require(fixture.vm.currentSession?.exerciseLogs[0])
        #expect(log.warmupSetCount == 2)
        #expect(log.loggedSets.map(\.weight) == [95, 135])
        #expect(log.loggedSets.allSatisfy { $0.setType == .warmup })
        #expect(fixture.vm.remainingRestTime == 0)
        #expect(!fixture.vm.isRestCountdownActive)
    }

    @Test func swapKeepsSupersetPartnerAndDoesNotStealFocus() throws {
        let fixture = try makeFixture()
        let partnerId = UUID()
        var session = fixture.session
        let partnerWE = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(exerciseId: partnerId, nameAtTimeOfLog: "Barbell Row")),
            recommendedSets: 3,
            recommendedReps: "8"
        )
        session.workout.exercises.append(partnerWE)
        session.exerciseLogs.append(ExerciseLog(id: UUID(), workoutExercise: partnerWE, loggedSets: []))
        session.activeExerciseIds = [fixture.bench.id, partnerId]
        fixture.vm.currentSession = session

        let action = InSessionCoachValidatedAction(
            kind: .swapExercise,
            summary: "Swap to Dumbbell Bench Press · 3×8",
            swapExercise: fixture.dumbbellBench,
            remainingSetCount: 3,
            targetReps: 8
        )
        #expect(fixture.vm.applyInSessionCoachAction(action, exerciseIndex: 0))
        #expect(fixture.vm.currentSession?.activeExerciseIds == [fixture.dumbbellBench.id, partnerId])
    }

    @Test func swapOntoSupersetPartnerIsRejectedAndKeepsUniqueActiveIds() throws {
        let fixture = try makeFixture()
        var session = fixture.session
        let partnerWE = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(from: fixture.dumbbellBench)),
            recommendedSets: 3,
            recommendedReps: "8"
        )
        session.workout.exercises.append(partnerWE)
        session.exerciseLogs.append(ExerciseLog(id: UUID(), workoutExercise: partnerWE, loggedSets: []))
        session.activeExerciseIds = [fixture.bench.id, fixture.dumbbellBench.id]
        fixture.vm.currentSession = session
        let context = try #require(fixture.vm.inSessionCoachLiveContext(exerciseIndex: 0, displayUnit: .pounds))
        #expect(context.occupiedExerciseIds.contains(fixture.dumbbellBench.id))

        let action = InSessionCoachValidatedAction(
            kind: .swapExercise,
            summary: "Swap to Dumbbell Bench Press · 3×8",
            swapExercise: fixture.dumbbellBench,
            remainingSetCount: 3,
            targetReps: 8
        )
        #expect(!fixture.vm.applyInSessionCoachAction(action, exerciseIndex: 0))
        #expect(fixture.vm.currentSession?.exerciseLogs[0].workoutExercise.exerciseId == fixture.bench.id)
        #expect(fixture.vm.currentSession?.activeExerciseIds == [fixture.bench.id, fixture.dumbbellBench.id])
        #expect(Set(fixture.vm.currentSession?.activeExerciseIds ?? []).count == 2)
    }

    @Test func addWarmupsReplacesLeadingRampAndAdvancesWarmupPrefills() throws {
        let fixture = try makeFixture()
        var session = fixture.session
        session.exerciseLogs[0].loggedSets = [
            LoggedSet(id: UUID(), weight: 45, reps: 10, restTime: 60, timestamp: Date(), setType: .warmup)
        ]
        session.exerciseLogs[0].prefilledSets = [
            LoggedSet(id: UUID(), weight: 45, reps: 10, restTime: 60, timestamp: Date(), setType: .warmup),
            LoggedSet(id: UUID(), weight: 185, reps: 8, restTime: 90, timestamp: Date(), setType: .working)
        ]
        fixture.vm.currentSession = session

        let action = InSessionCoachValidatedAction(
            kind: .addWarmupSets,
            summary: "Add 2 warm-up sets · 95 lb, 135 lb",
            warmupSets: [
                WarmupSetPrescription(weightLb: 95, reps: 8),
                WarmupSetPrescription(weightLb: 135, reps: 5)
            ]
        )
        #expect(fixture.vm.applyInSessionCoachAction(action, exerciseIndex: 0))
        let log = try #require(fixture.vm.currentSession?.exerciseLogs[0])
        #expect(log.loggedSets.map(\.weight) == [95, 135])
        #expect(log.prefilledSetCursor == 1)
        #expect(log.prefilledSetForUpcomingLog()?.setType == .working)

        let draft = InSessionCoachSessionMutator.workingDraftAfterApply(for: log)
        #expect(draft.weightLb == 185)
        #expect(draft.reps == 8)
    }

    @Test func workingDraftAfterWarmupApplyDoesNotCopyWarmupLoad() throws {
        let fixture = try makeFixture()
        var session = fixture.session
        session.exerciseLogs[0].loggedSets = [
            LoggedSet(id: UUID(), weight: 95, reps: 8, restTime: 60, timestamp: Date(), setType: .warmup),
            LoggedSet(id: UUID(), weight: 135, reps: 5, restTime: 60, timestamp: Date(), setType: .warmup)
        ]
        let log = session.exerciseLogs[0]
        let draft = InSessionCoachSessionMutator.workingDraftAfterApply(for: log)
        #expect(draft.weightLb == 0)
        #expect(draft.reps == 8)
        #expect(draft.weightLb != 135)

        let preserved = InSessionCoachSessionMutator.workingDraftAfterApply(
            for: log,
            previousWorkingWeightLb: 185,
            previousWorkingReps: 8,
            preservePreviousWorkingDraft: true
        )
        #expect(preserved.weightLb == 185)
        #expect(preserved.reps == 8)
        #expect(preserved.weightLb != 135)
    }

    @Test func warmupApplyKeepsWorkingDraftWhenSessionHasNoWorkingTarget() throws {
        let fixture = try makeFixture()
        var session = fixture.session
        session.exerciseLogs[0].loggedSets = [
            LoggedSet(id: UUID(), weight: 95, reps: 8, restTime: 60, timestamp: Date(), setType: .warmup),
            LoggedSet(id: UUID(), weight: 135, reps: 5, restTime: 60, timestamp: Date(), setType: .warmup)
        ]
        fixture.vm.currentSession = session
        let action = InSessionCoachValidatedAction(
            kind: .addWarmupSets,
            summary: "Add 2 warm-up sets · 95 lb, 135 lb",
            warmupSets: [
                WarmupSetPrescription(weightLb: 95, reps: 8),
                WarmupSetPrescription(weightLb: 135, reps: 5)
            ]
        )
        #expect(fixture.vm.applyInSessionCoachAction(action, exerciseIndex: 0))
        #expect(fixture.vm.lastCoachApplyKind == .addWarmupSets)
        let log = try #require(fixture.vm.currentSession?.exerciseLogs[0])
        let draft = InSessionCoachSessionMutator.workingDraftAfterApply(
            for: log,
            previousWorkingWeightLb: 185,
            previousWorkingReps: 8,
            preservePreviousWorkingDraft: true
        )
        #expect(draft.weightLb == 185)
        #expect(draft.reps == 8)
        #expect(log.prefilledSets.isEmpty)
        #expect(log.loggedSets.allSatisfy { $0.setType == .warmup })
    }

    @Test func warmupDraftSnapshotRestoresBodyweightAndUnilateralFields() {
        let store = SetEntryDraftStore()
        let logId = UUID()
        store.weightByLogId[logId] = 0
        store.repsByLogId[logId] = 8
        store.initializedLogIds.insert(logId)
        store.bodyweightModeLogIds.insert(logId)
        store.bodyweightAddedByLogId[logId] = 25
        store.bodyweightAssistedByLogId[logId] = 0
        store.bodyweightAddedTextByLogId[logId] = "25"
        store.leftWeightByLogId[logId] = 40
        store.leftRepsByLogId[logId] = 8
        store.rightWeightByLogId[logId] = 40
        store.rightRepsByLogId[logId] = 7
        store.setTypeByLogId[logId] = .working

        let snapshot = store.snapshot(logId: logId)
        store.clear(logId: logId)
        #expect(store.repsByLogId[logId] == nil)
        #expect(!store.bodyweightModeLogIds.contains(logId))
        #expect(store.leftRepsByLogId[logId] == nil)

        store.restore(snapshot)
        let restoredReps = store.repsByLogId[logId]
        let restoredAdded = store.bodyweightAddedByLogId[logId]
        let restoredLeftReps = store.leftRepsByLogId[logId]
        let restoredRightReps = store.rightRepsByLogId[logId]
        let bodyweightMode = store.bodyweightModeLogIds.contains(logId)
        #expect(restoredReps == 8)
        #expect(bodyweightMode)
        #expect(restoredAdded == 25)
        #expect(restoredLeftReps == 8)
        #expect(restoredRightReps == 7)
        #expect(store.initializedLogIds.contains(logId))
    }

    @Test func skippedWarmupTemplateIsNotKeptAsTheWorkingDraft() throws {
        let fixture = try makeFixture()
        var session = fixture.session
        session.exerciseLogs[0].prefilledSets = [
            LoggedSet(id: UUID(), weight: 45, reps: 10, restTime: 60, timestamp: Date(), setType: .warmup),
            LoggedSet(id: UUID(), weight: 185, reps: 8, restTime: 90, timestamp: Date(), setType: .working)
        ]
        fixture.vm.currentSession = session
        let action = InSessionCoachValidatedAction(
            kind: .addWarmupSets,
            summary: "Add 2 warm-up sets · 95 lb, 135 lb",
            warmupSets: [
                WarmupSetPrescription(weightLb: 95, reps: 8),
                WarmupSetPrescription(weightLb: 135, reps: 5)
            ]
        )
        let cursorBefore = fixture.vm.currentSession?.exerciseLogs[0].prefilledSetCursor ?? 0
        #expect(fixture.vm.applyInSessionCoachAction(action, exerciseIndex: 0))
        let log = try #require(fixture.vm.currentSession?.exerciseLogs[0])
        let skippedWarmup = InSessionCoachSessionMutator.draftMatchesSkippedWarmupTemplate(
            for: log,
            cursorBeforeApply: cursorBefore,
            weightLb: 45,
            reps: 10
        )
        let editedWorking = InSessionCoachSessionMutator.draftMatchesSkippedWarmupTemplate(
            for: log,
            cursorBeforeApply: cursorBefore,
            weightLb: 185,
            reps: 8
        )
        let alreadyConsumedWarmup = InSessionCoachSessionMutator.draftMatchesSkippedWarmupTemplate(
            for: log,
            cursorBeforeApply: log.prefilledSetCursor,
            weightLb: 45,
            reps: 10
        )
        #expect(skippedWarmup)
        #expect(!editedWorking)
        #expect(!alreadyConsumedWarmup)
        #expect(log.prefilledSetForUpcomingLog()?.weight == 185)
        #expect(fixture.vm.lastCoachApplyPrefillCursorBefore == cursorBefore)
    }

    @Test func workingDraftAfterTargetApplyUsesUpdatedPrefill() throws {
        let fixture = try makeFixture()
        var session = fixture.session
        session.exerciseLogs[0].loggedSets = [
            LoggedSet(id: UUID(), weight: 95, reps: 8, restTime: 60, timestamp: Date(), setType: .warmup)
        ]
        session.exerciseLogs[0].prefilledSets = [
            LoggedSet(id: UUID(), weight: 175, reps: 6, restTime: 90, timestamp: Date(), setType: .working)
        ]
        let draft = InSessionCoachSessionMutator.workingDraftAfterApply(for: session.exerciseLogs[0])
        #expect(draft.weightLb == 175)
        #expect(draft.reps == 6)
    }

    @Test func liveContextSkipsWarmupPrefillForWorkingTarget() throws {
        let fixture = try makeFixture()
        var session = fixture.session
        session.exerciseLogs[0].prefilledSets = [
            LoggedSet(id: UUID(), weight: 95, reps: 8, restTime: 60, timestamp: Date(), setType: .warmup),
            LoggedSet(id: UUID(), weight: 185, reps: 8, restTime: 90, timestamp: Date(), setType: .working)
        ]
        fixture.vm.currentSession = session
        let context = try #require(fixture.vm.inSessionCoachLiveContext(exerciseIndex: 0, displayUnit: .pounds))
        #expect(context.currentTargetWeightLb == 185)
        #expect(context.currentTargetReps == 8)
    }

    @Test func adjustTargetDoesNotAddASetAfterCompletion() throws {
        let fixture = try makeFixture()
        fixture.vm.currentSession = fixture.session
        for _ in 0..<3 {
            #expect(fixture.vm.logSet(exerciseIndex: 0, weight: 185, reps: 8, restTime: 0))
        }
        let action = InSessionCoachValidatedAction(
            kind: .adjustTarget,
            summary: "Adjust remaining sets to 175 lb × 8",
            remainingSetCount: 0,
            targetWeightLb: 175,
            targetReps: 6
        )
        #expect(!fixture.vm.applyInSessionCoachAction(action, exerciseIndex: 0))
        let log = try #require(fixture.vm.currentSession?.exerciseLogs[0])
        #expect(log.workingSetCount == 3)
        #expect(log.prefilledSets.isEmpty)
        #expect(log.workoutExercise.recommendedReps == "8")
    }

    @Test func conversationTurnsIncludePriorCoachReplies() async {
        let fixture: Fixture
        do {
            fixture = try makeFixture()
        } catch {
            Issue.record("Could not make fixture: \(error)")
            return
        }
        fixture.vm.currentSession = fixture.session
        let viewModel = InSessionCoachViewModel()
        guard let context = fixture.vm.inSessionCoachLiveContext(exerciseIndex: 0, displayUnit: .pounds) else {
            Issue.record("Missing live Coach context")
            return
        }
        viewModel.refresh(context: context, catalog: fixture.catalog)
        viewModel.draft = "Should I swap?"
        var firstConversation: [(role: String, content: String)] = []
        await viewModel.send { conversation, _ in
            firstConversation = conversation
            return "Yes, dumbbells are open."
        }
        let firstCount = firstConversation.count
        #expect(firstCount == 1)
        viewModel.draft = "Use that swap."
        var secondConversation: [(role: String, content: String)] = []
        await viewModel.send { conversation, _ in
            secondConversation = conversation
            return "Apply the dumbbell swap."
        }
        let secondRoles = secondConversation.map(\.role)
        let secondLastContent = secondConversation.last?.content
        let turnCount = viewModel.conversationTurns().count
        #expect(secondRoles == ["user", "assistant", "user"])
        #expect(secondLastContent == "Use that swap.")
        #expect(turnCount == 4)
    }

    @Test func conversationTurnsSkipFailedCoachReplies() async {
        let fixture: Fixture
        do {
            fixture = try makeFixture()
        } catch {
            Issue.record("Could not make fixture: \(error)")
            return
        }
        fixture.vm.currentSession = fixture.session
        let viewModel = InSessionCoachViewModel()
        guard let context = fixture.vm.inSessionCoachLiveContext(exerciseIndex: 0, displayUnit: .pounds) else {
            Issue.record("Missing live Coach context")
            return
        }
        viewModel.refresh(context: context, catalog: fixture.catalog)
        viewModel.draft = "Should I swap?"
        await sendFailingCoachReply(viewModel)
        let messageCount = viewModel.messages.count
        let hasFailureNotice = viewModel.messages.contains(where: \.isFailureNotice)
        let errorBanner = viewModel.errorBanner
        #expect(messageCount == 2)
        #expect(hasFailureNotice)
        #expect(errorBanner == "Coach could not answer just now. Try again.")

        viewModel.draft = "Use that swap."
        var retryConversation: [(role: String, content: String)] = []
        await viewModel.send { conversation, _ in
            retryConversation = conversation
            return "Apply the dumbbell swap."
        }
        let retryRoles = retryConversation.map(\.role)
        let retryContents = retryConversation.map(\.content)
        let turnContents = viewModel.conversationTurns().map(\.content)
        let leakedFailure = turnContents.contains { $0.contains("could not answer") }
        #expect(retryRoles == ["user"])
        #expect(retryContents == ["Use that swap."])
        #expect(turnContents == ["Use that swap.", "Apply the dumbbell swap."])
        #expect(!leakedFailure)
    }

    private func sendFailingCoachReply(_ viewModel: InSessionCoachViewModel) async {
        await viewModel.send { _, _ in
            throw InSessionCoachTestSendError()
        }
    }

    private struct Fixture {
        let dm: DataManager
        let vm: CurrentWorkoutSessionViewModel
        let session: WorkoutSession
        let bench: Exercise
        let dumbbellBench: Exercise
        var catalog: [Exercise] { [bench, dumbbellBench] }
    }

    private func makeFixture() throws -> Fixture {
        let container = try makeInMemoryContainer()
        let dm = DataManager(modelContainer: container)
        let bench = Exercise(
            id: UUID(),
            name: "Barbell Bench Press",
            description: "Press",
            targetedMuscles: [.chest]
        )
        let dumbbellBench = Exercise(
            id: UUID(),
            name: "Dumbbell Bench Press",
            description: "Flat dumbbell press",
            targetedMuscles: [.chest]
        )
        dm.globalExercises = [bench, dumbbellBench]
        let vm = CurrentWorkoutSessionViewModel(dataManager: dm)
        let we = WorkoutExercise(
            id: UUID(),
            resolution: .concrete(ExerciseSnapshot(from: bench)),
            recommendedSets: 3,
            recommendedReps: "8"
        )
        let session = WorkoutSession(
            id: UUID(),
            workout: Workout(id: UUID(), name: "Push", exercises: [we]),
            startTime: Date(),
            exerciseLogs: [ExerciseLog(id: UUID(), workoutExercise: we, loggedSets: [])],
            activeExerciseIds: [bench.id]
        )
        return Fixture(dm: dm, vm: vm, session: session, bench: bench, dumbbellBench: dumbbellBench)
    }

    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [config])
    }
}

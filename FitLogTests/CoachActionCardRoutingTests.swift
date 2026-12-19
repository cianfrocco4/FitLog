//
//  CoachActionCardRoutingTests.swift
//  FitLogTests
//
//  Apply gating, Before → After diffs, Undo, template defaults, and silent fallback.
//

import Foundation
import SwiftData
import Testing
@testable import FitLog

@Suite @MainActor
struct CoachActionCardRoutingTests {
    private let ohpId = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    private let lateralId = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
    private let benchId = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!

    @Test func receivingActionsDoesNotMutateUntilApply() {
        var router = CoachActionCardRouter(mutableState: baseState())
        let original = router.mutableState
        let ingested = CoachActionCardRouter.ingest(raw: adjustmentReply(applyToTemplate: false), context: readyContext())

        #expect(ingested.reply == "Ease the bench load.")
        #expect(ingested.actionCards.count == 1)
        #expect(ingested.actionCards.first?.state == .ready)
        #expect(router.mutableState == original)
        #expect(router.applier.appliedActionIds.isEmpty)

        let applied = router.apply(ingested.actionCards[0])
        #expect(applied.state == .applied)
        #expect(router.mutableState != original)
        #expect(router.mutableState.activeSession?.exercises.first(where: { $0.exerciseId == benchId })?.targetWeightLb == 165)
    }

    @Test func beforeAfterDiffsCoverSupportedKinds() {
        let swap = CoachActionCardRouter.ingest(raw: swapReply(), context: readyContext())
        #expect(swap.actionCards.first?.diff?.compactPill == "Barbell OHP → Seated DB Lateral Raise (3 × 10–12)")
        #expect(CoachActionCardRouter.compactDiffText(for: swap.actionCards[0])?.contains("→") == true)

        let adjustment = CoachActionCardRouter.ingest(raw: adjustmentReply(applyToTemplate: false), context: readyContext())
        #expect(adjustment.actionCards.first?.diff?.compactPill == "185 lb × 8 (3 sets) → 165 lb × 8 (2 sets)")

        let rest = CoachActionCardRouter.ingest(raw: restDayReply(), context: readyContext())
        #expect(rest.actionCards.first?.diff?.compactPill == "Thu: Legs → Rest Day")
    }

    @Test func applyThenUndoRestoresSnapshotAndUndoneState() {
        var router = CoachActionCardRouter(mutableState: baseState())
        let original = router.mutableState
        let ingested = CoachActionCardRouter.ingest(raw: swapReply(), context: readyContext())
        let card = ingested.actionCards[0]

        let applied = router.apply(card)
        #expect(applied.state == .applied)
        #expect(router.mutableState.activeSession?.exercises.first?.exerciseId == lateralId)
        #expect(router.latestAppliedActionId == card.id)

        let undone = router.undo(card.id, card: applied)
        #expect(undone.state == .undone)
        #expect(router.mutableState == original)
        #expect(router.latestAppliedActionId == nil)

        let reapplied = router.apply(undone)
        #expect(reapplied.state == .applied)
        #expect(router.mutableState.activeSession?.exercises.first?.exerciseId == lateralId)
    }

    @Test func applyToTemplateDefaultsFalseAndLeavesTemplateUntouched() {
        var router = CoachActionCardRouter(mutableState: baseState())
        let originalTemplate = router.mutableState.template
        let ingested = CoachActionCardRouter.ingest(
            raw: adjustmentReply(applyToTemplate: true),
            context: readyContext()
        )

        #expect(ingested.actionCards.first?.applyToTemplate == false)
        if case .applySessionAdjustment(let payload) = ingested.actionCards.first?.payload {
            #expect(payload.applyToTemplate == false)
        } else {
            Issue.record("Expected session adjustment payload")
        }

        _ = router.apply(ingested.actionCards[0])
        #expect(router.mutableState.template == originalTemplate)
        #expect(router.mutableState.activeSession?.exercises.first(where: { $0.exerciseId == benchId })?.sets == 2)
    }

    @Test func missingPrerequisiteDisablesCardAndInvalidActionsFallBackSilently() {
        var noSession = readyContext()
        noSession.activeSessionExercises = nil
        noSession.todayWorkoutExercises = nil

        let disabled = CoachActionCardRouter.ingest(raw: adjustmentReply(applyToTemplate: false), context: noSession)
        #expect(disabled.reply == "Ease the bench load.")
        #expect(disabled.actionCards.count == 1)
        #expect(disabled.actionCards.first?.state == .disabled(reason: "Start a workout to apply"))

        var router = CoachActionCardRouter(mutableState: CoachActionMutableState())
        let ignored = router.apply(disabled.actionCards[0])
        #expect(ignored.state == .disabled(reason: "Start a workout to apply"))
        #expect(router.applier.appliedActionIds.isEmpty)

        let mixed = """
        Keep the rest of the session honest.

        ```json
        {
          "schemaVersion": 1,
          "reply": "Keep the rest of the session honest.",
          "actions": [
            {
              "kind": "swap_exercise",
              "title": "Broken swap",
              "payload": {
                "targetScope": "active_session",
                "fromExerciseId": "not-a-uuid",
                "toExerciseId": "\(lateralId.uuidString)"
              }
            },
            {
              "kind": "openPlanTab",
              "title": "Review Push A",
              "detail": "Keep bench steady."
            }
          ]
        }
        ```
        """
        let fallback = CoachActionCardRouter.ingest(raw: mixed, context: readyContext())
        #expect(fallback.reply == "Keep the rest of the session honest.")
        #expect(fallback.actionCards.isEmpty)
        #expect(fallback.navigationActions.count == 1)
        #expect(fallback.navigationActions.first?.kind == .openPlanTab)
    }

    @Test func revalidationRejectDisablesReadyCardAndNoOpApplyStaysReady() {
        let ingested = CoachActionCardRouter.ingest(raw: adjustmentReply(applyToTemplate: false), context: readyContext())
        var stale = ingested.actionCards[0]
        #expect(stale.state == .ready)

        var unsafe = readyContext()
        unsafe.activeSessionExercises = [
            CoachActionExerciseSnapshot(
                exerciseId: benchId,
                name: "Bench Press",
                workingWeightLb: 400,
                reps: 5,
                sets: 3,
                recommendedReps: "5"
            )
        ]
        let refreshed = CoachActionCardRouter.refreshedReadiness([stale], context: unsafe)
        guard case .disabled = refreshed[0].state else {
            Issue.record("Unsafe revalidation should disable the card")
            return
        }

        var router = CoachActionCardRouter(mutableState: CoachActionMutableState())
        stale.state = .ready
        let ignored = router.apply(stale)
        #expect(ignored.state == .ready)
        #expect(router.applier.appliedActionIds.isEmpty)
    }

    @Test func viewModelIngestDoesNotMutateSessionUntilApplyThenUndoRestores() throws {
        let fixture = try makeLiveFixture()
        let viewModel = CoachChatViewModel()
        viewModel.bindLiveActionContext(currentVM: fixture.currentVM, displayUnit: .pounds)

        let originalSessionSets = fixture.currentVM.currentSession?.exerciseLogs.first?.workoutExercise.recommendedSets
        let originalLibrarySets = fixture.dataVM.workout(id: fixture.libraryId)?.exercises.first?.recommendedSets
        let message = CoachChatMessage(role: .assistant, text: "")
        viewModel.appendMessageForTesting(message)

        let raw = liveAdjustmentReply(
            exerciseId: fixture.exerciseId,
            weight: fixture.adjustedWeight,
            sets: 2
        )
        viewModel.ingestAssistantReplyForTesting(raw, messageID: message.id, dataVM: fixture.dataVM)

        #expect(viewModel.messages.first?.text == "Ease the working sets.")
        #expect(viewModel.messages.first?.actionCards.count == 1)
        #expect(viewModel.messages.first?.actionCards.first?.applyToTemplate == false)
        #expect(fixture.currentVM.currentSession?.exerciseLogs.first?.workoutExercise.recommendedSets == originalSessionSets)
        #expect(fixture.dataVM.workout(id: fixture.libraryId)?.exercises.first?.recommendedSets == originalLibrarySets)

        let cardId = try #require(viewModel.messages.first?.actionCards.first?.id)
        #expect(viewModel.applyActionCard(actionID: cardId, messageID: message.id, dataVM: fixture.dataVM))
        #expect(viewModel.messages.first?.actionCards.first?.state == .applied)
        #expect(fixture.currentVM.currentSession?.exerciseLogs.first?.workoutExercise.recommendedSets == 2)
        #expect(fixture.dataVM.workout(id: fixture.libraryId)?.exercises.first?.recommendedSets == originalLibrarySets)

        #expect(viewModel.undoActionCard(actionID: cardId, messageID: message.id, dataVM: fixture.dataVM))
        #expect(viewModel.messages.first?.actionCards.first?.state == .undone)
        #expect(fixture.currentVM.currentSession?.exerciseLogs.first?.workoutExercise.recommendedSets == originalSessionSets)
        #expect(fixture.dataVM.workout(id: fixture.libraryId)?.exercises.first?.recommendedSets == originalLibrarySets)
    }

    @Test func viewModelMissingSessionDisablesApply() throws {
        let fixture = try makeLiveFixture(startSession: false)
        let viewModel = CoachChatViewModel()
        viewModel.bindLiveActionContext(currentVM: fixture.currentVM, displayUnit: .pounds)
        let message = CoachChatMessage(role: .assistant, text: "")
        viewModel.appendMessageForTesting(message)
        viewModel.ingestAssistantReplyForTesting(
            liveAdjustmentReply(exerciseId: fixture.exerciseId, weight: fixture.adjustedWeight, sets: 2),
            messageID: message.id,
            dataVM: fixture.dataVM
        )

        #expect(viewModel.messages.first?.actionCards.first?.state == .disabled(reason: "Start a workout to apply"))
        let cardId = try #require(viewModel.messages.first?.actionCards.first?.id)
        #expect(viewModel.applyActionCard(actionID: cardId, messageID: message.id, dataVM: fixture.dataVM) == false)
        #expect(fixture.currentVM.currentSession == nil)
    }

    @Test func coachSwapClearsLoggedSetsAndUndoRestoresThem() throws {
        let fixture = try makeLiveFixture()
        guard fixture.dataVM.globalExercises.count >= 2 else {
            Issue.record("Need two catalog exercises for a swap")
            return
        }
        let replacement = fixture.dataVM.globalExercises[1]
        let viewModel = CoachChatViewModel()
        viewModel.bindLiveActionContext(currentVM: fixture.currentVM, displayUnit: .pounds)
        let message = CoachChatMessage(role: .assistant, text: "")
        viewModel.appendMessageForTesting(message)

        let raw = """
        Swap the lift.

        ```json
        {
          "schemaVersion": 1,
          "reply": "Swap the lift.",
          "actions": [
            {
              "kind": "swap_exercise",
              "title": "Swap exercise",
              "detail": "Use a nearby variation.",
              "payload": {
                "targetScope": "active_session",
                "fromExerciseId": "\(fixture.exerciseId.uuidString)",
                "toExerciseId": "\(replacement.id.uuidString)",
                "preservePrescription": true
              }
            }
          ]
        }
        ```
        """
        viewModel.ingestAssistantReplyForTesting(raw, messageID: message.id, dataVM: fixture.dataVM)
        let cardId = try #require(viewModel.messages.first?.actionCards.first?.id)
        #expect(fixture.currentVM.currentSession?.exerciseLogs.first?.loggedSets.isEmpty == false)

        #expect(viewModel.applyActionCard(actionID: cardId, messageID: message.id, dataVM: fixture.dataVM))
        #expect(fixture.currentVM.currentSession?.exerciseLogs.first?.workoutExercise.exerciseId == replacement.id)
        #expect(fixture.currentVM.currentSession?.exerciseLogs.first?.loggedSets.isEmpty == true)

        #expect(viewModel.undoActionCard(actionID: cardId, messageID: message.id, dataVM: fixture.dataVM))
        #expect(fixture.currentVM.currentSession?.exerciseLogs.first?.workoutExercise.exerciseId == fixture.exerciseId)
        #expect(fixture.currentVM.currentSession?.exerciseLogs.first?.loggedSets.isEmpty == false)
    }

    @Test func earlierTrainingDaySwapPlacesWorkoutOnLaterRestDay() throws {
        let fixture = try makeDynamicProgramFixture()
        let viewModel = CoachChatViewModel()
        viewModel.bindLiveActionContext(currentVM: fixture.currentVM, displayUnit: .pounds)

        let swapMessage = CoachChatMessage(role: .assistant, text: "")
        viewModel.appendMessageForTesting(swapMessage)
        viewModel.ingestAssistantReplyForTesting(
            swapDaysReply(dayIndex: 1, swapWithDayIndex: 5),
            messageID: swapMessage.id,
            dataVM: fixture.dataVM
        )
        let swapId = try #require(viewModel.messages.first?.actionCards.first?.id)
        #expect(viewModel.applyActionCard(actionID: swapId, messageID: swapMessage.id, dataVM: fixture.dataVM))

        let swapped = CoachActionLiveStateAdapter.mutableState(dataVM: fixture.dataVM, currentVM: fixture.currentVM)
        #expect(swapped.mesocycleDays.first(where: { $0.dayIndex == 1 })?.isRestDay == true)
        #expect(swapped.mesocycleDays.first(where: { $0.dayIndex == 5 })?.isRestDay == false)
        #expect(swapped.mesocycleDays.first(where: { $0.dayIndex == 5 })?.exercises.first?.exerciseId == fixture.exerciseId)
        #expect(fixture.dataVM.workout(id: fixture.libraryId)?.exercises.first?.recommendedSets == 3)
    }

    @Test func volumeEditPersistsOnOverrideWorkoutDay() throws {
        let fixture = try makeDynamicProgramFixture()
        let viewModel = CoachChatViewModel()
        viewModel.bindLiveActionContext(currentVM: fixture.currentVM, displayUnit: .pounds)

        let swapMessage = CoachChatMessage(role: .assistant, text: "")
        viewModel.appendMessageForTesting(swapMessage)
        viewModel.ingestAssistantReplyForTesting(
            swapDaysReply(dayIndex: 1, swapWithDayIndex: 5),
            messageID: swapMessage.id,
            dataVM: fixture.dataVM
        )
        let swapId = try #require(viewModel.messages.last?.actionCards.first?.id)
        #expect(viewModel.applyActionCard(actionID: swapId, messageID: swapMessage.id, dataVM: fixture.dataVM))

        let volumeMessage = CoachChatMessage(role: .assistant, text: "")
        viewModel.appendMessageForTesting(volumeMessage)
        viewModel.ingestAssistantReplyForTesting(
            volumeReply(dayIndex: 5, setDelta: -1),
            messageID: volumeMessage.id,
            dataVM: fixture.dataVM
        )
        #expect(viewModel.messages.last?.actionCards.first?.state == .ready)
        let volumeId = try #require(viewModel.messages.last?.actionCards.first?.id)
        #expect(viewModel.applyActionCard(actionID: volumeId, messageID: volumeMessage.id, dataVM: fixture.dataVM))

        let updated = CoachActionLiveStateAdapter.mutableState(dataVM: fixture.dataVM, currentVM: fixture.currentVM)
        #expect(updated.mesocycleDays.first(where: { $0.dayIndex == 5 })?.exercises.first?.sets == 2)
        #expect(fixture.dataVM.workout(id: fixture.libraryId)?.exercises.first?.recommendedSets == 2)
    }

    @Test func swapOntoOverriddenRestDayPlacesDonorWorkout() throws {
        let fixture = try makeDynamicProgramFixture()
        let otherExercise = try #require(fixture.dataVM.globalExercises.dropFirst().first)
        let otherId = fixture.dataVM.createWorkout(name: "Override Day")
        var other = try #require(fixture.dataVM.workout(id: otherId))
        other.exercises = [
            WorkoutExercise(
                id: UUID(),
                exercise: otherExercise,
                recommendedSets: 4,
                recommendedReps: "10"
            )
        ]
        fixture.dataVM.updateWorkout(other)

        let friday = dateForWeekday(5)
        let fridayKey = TrainingProgramState.dayKey(for: friday)
        fixture.dataVM.setTrainingDayOverride(dayKey: fridayKey, intent: .workout, planRef: .workout(otherId))

        let viewModel = CoachChatViewModel()
        viewModel.bindLiveActionContext(currentVM: fixture.currentVM, displayUnit: .pounds)
        let swapMessage = CoachChatMessage(role: .assistant, text: "")
        viewModel.appendMessageForTesting(swapMessage)
        viewModel.ingestAssistantReplyForTesting(
            swapDaysReply(dayIndex: 1, swapWithDayIndex: 5),
            messageID: swapMessage.id,
            dataVM: fixture.dataVM
        )
        let swapId = try #require(viewModel.messages.first?.actionCards.first?.id)
        #expect(viewModel.applyActionCard(actionID: swapId, messageID: swapMessage.id, dataVM: fixture.dataVM))

        let mondayKey = TrainingProgramState.dayKey(for: dateForWeekday(1))
        #expect(fixture.dataVM.trainingProgram.dayOverrides[fridayKey]?.planRef?.libraryWorkoutId == fixture.libraryId)
        #expect(fixture.dataVM.trainingProgram.dayOverrides[mondayKey]?.planRef?.libraryWorkoutId == otherId)
        #expect(fixture.dataVM.workout(id: fixture.libraryId)?.exercises.first?.exerciseId == fixture.exerciseId)
        #expect(fixture.dataVM.workout(id: fixture.libraryId)?.exercises.first?.recommendedSets == 3)
        #expect(fixture.dataVM.workout(id: otherId)?.exercises.first?.recommendedSets == 4)
        #expect(fixture.dataVM.workout(id: otherId)?.exercises.first?.exerciseId == otherExercise.id)
        let swapped = CoachActionLiveStateAdapter.mutableState(dataVM: fixture.dataVM, currentVM: fixture.currentVM)
        #expect(swapped.mesocycleDays.first(where: { $0.dayIndex == 5 })?.exercises.first?.exerciseId == fixture.exerciseId)
        #expect(swapped.mesocycleDays.first(where: { $0.dayIndex == 1 })?.exercises.first?.exerciseId == otherExercise.id)
    }

    @Test func volumeEditOnOverriddenTrainingDayUpdatesLiveWorkout() throws {
        let fixture = try makeDynamicProgramFixture()
        let otherExercise = try #require(fixture.dataVM.globalExercises.dropFirst().first)
        let otherId = fixture.dataVM.createWorkout(name: "Override Day")
        var other = try #require(fixture.dataVM.workout(id: otherId))
        other.exercises = [
            WorkoutExercise(
                id: UUID(),
                exercise: otherExercise,
                recommendedSets: 4,
                recommendedReps: "10"
            )
        ]
        fixture.dataVM.updateWorkout(other)
        fixture.dataVM.setTrainingDayOverride(
            dayKey: TrainingProgramState.dayKey(for: dateForWeekday(5)),
            intent: .workout,
            planRef: .workout(otherId)
        )

        let viewModel = CoachChatViewModel()
        viewModel.bindLiveActionContext(currentVM: fixture.currentVM, displayUnit: .pounds)
        let swapMessage = CoachChatMessage(role: .assistant, text: "")
        viewModel.appendMessageForTesting(swapMessage)
        viewModel.ingestAssistantReplyForTesting(
            swapDaysReply(dayIndex: 1, swapWithDayIndex: 5),
            messageID: swapMessage.id,
            dataVM: fixture.dataVM
        )
        let swapId = try #require(viewModel.messages.last?.actionCards.first?.id)
        #expect(viewModel.applyActionCard(actionID: swapId, messageID: swapMessage.id, dataVM: fixture.dataVM))

        let volumeMessage = CoachChatMessage(role: .assistant, text: "")
        viewModel.appendMessageForTesting(volumeMessage)
        viewModel.ingestAssistantReplyForTesting(
            volumeReply(dayIndex: 1, setDelta: -1),
            messageID: volumeMessage.id,
            dataVM: fixture.dataVM
        )
        let volumeId = try #require(viewModel.messages.last?.actionCards.first?.id)
        #expect(viewModel.applyActionCard(actionID: volumeId, messageID: volumeMessage.id, dataVM: fixture.dataVM))

        #expect(fixture.dataVM.workout(id: otherId)?.exercises.first?.recommendedSets == 3)
        #expect(fixture.dataVM.workout(id: fixture.libraryId)?.exercises.first?.recommendedSets == 3)
        let updated = CoachActionLiveStateAdapter.mutableState(dataVM: fixture.dataVM, currentVM: fixture.currentVM)
        #expect(updated.mesocycleDays.first(where: { $0.dayIndex == 1 })?.exercises.first?.sets == 3)
    }

    @Test func swappingIdenticalTrainingDaysKeepsEachLibraryWorkout() throws {
        let fixture = try makeTwoDayDynamicProgramFixture()
        let viewModel = CoachChatViewModel()
        viewModel.bindLiveActionContext(currentVM: fixture.currentVM, displayUnit: .pounds)
        let swapMessage = CoachChatMessage(role: .assistant, text: "")
        viewModel.appendMessageForTesting(swapMessage)
        viewModel.ingestAssistantReplyForTesting(
            swapDaysReply(dayIndex: 1, swapWithDayIndex: 3),
            messageID: swapMessage.id,
            dataVM: fixture.dataVM
        )
        let swapId = try #require(viewModel.messages.first?.actionCards.first?.id)
        let before = CoachActionLiveStateAdapter.mutableState(dataVM: fixture.dataVM, currentVM: fixture.currentVM)
        #expect(before.mesocycleDays.first(where: { $0.dayIndex == 1 })?.isRestDay == false)
        #expect(before.mesocycleDays.first(where: { $0.dayIndex == 3 })?.isRestDay == false)
        let mondayKey = TrainingProgramState.dayKey(for: dateForWeekday(1))
        let wednesdayKey = TrainingProgramState.dayKey(for: dateForWeekday(3))
        freezePastTrainingDaysIfNeeded(fixture)
        let frozenBefore = fixture.dataVM.trainingProgram.frozenCalendarDays

        #expect(viewModel.applyActionCard(actionID: swapId, messageID: swapMessage.id, dataVM: fixture.dataVM))

        let mondayAfter = fixture.dataVM.trainingProgram.dayOverrides[mondayKey]?.planRef?.libraryWorkoutId
        let wednesdayAfter = fixture.dataVM.trainingProgram.dayOverrides[wednesdayKey]?.planRef?.libraryWorkoutId
        #expect(mondayAfter != nil)
        #expect(wednesdayAfter != nil)
        #expect(mondayAfter != wednesdayAfter)
        #expect(Set([mondayAfter, wednesdayAfter].compactMap { $0 }) == Set([fixture.mondayWorkoutId, fixture.wednesdayWorkoutId]))
        #expect(fixture.dataVM.workout(id: fixture.mondayWorkoutId)?.exercises.first?.recommendedSets == 3)
        #expect(fixture.dataVM.workout(id: fixture.wednesdayWorkoutId)?.exercises.first?.recommendedSets == 3)
        let after = CoachActionLiveStateAdapter.mutableState(dataVM: fixture.dataVM, currentVM: fixture.currentVM)
        #expect(after.mesocycleDays.first(where: { $0.dayIndex == 1 })?.isRestDay == false)
        #expect(after.mesocycleDays.first(where: { $0.dayIndex == 3 })?.isRestDay == false)

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        if calendar.startOfDay(for: dateForWeekday(1)) < today {
            #expect(fixture.dataVM.trainingProgram.frozenCalendarDays[mondayKey]?.workoutRef?.libraryWorkoutId == fixture.wednesdayWorkoutId)
        } else {
            #expect(fixture.dataVM.trainingProgram.frozenCalendarDays[mondayKey] == frozenBefore[mondayKey])
        }
        if calendar.startOfDay(for: dateForWeekday(3)) < today {
            #expect(fixture.dataVM.trainingProgram.frozenCalendarDays[wednesdayKey]?.workoutRef?.libraryWorkoutId == fixture.mondayWorkoutId)
        } else {
            #expect(fixture.dataVM.trainingProgram.frozenCalendarDays[wednesdayKey] == frozenBefore[wednesdayKey])
        }
    }

    @Test func swappingUnscheduledDaysDoesNotPinRestOverrides() throws {
        let fixture = try makeTwoDayDynamicProgramFixture()
        let viewModel = CoachChatViewModel()
        viewModel.bindLiveActionContext(currentVM: fixture.currentVM, displayUnit: .pounds)
        let swapMessage = CoachChatMessage(role: .assistant, text: "")
        viewModel.appendMessageForTesting(swapMessage)
        viewModel.ingestAssistantReplyForTesting(
            swapDaysReply(dayIndex: 0, swapWithDayIndex: 6),
            messageID: swapMessage.id,
            dataVM: fixture.dataVM
        )
        let swapId = try #require(viewModel.messages.first?.actionCards.first?.id)
        #expect(viewModel.applyActionCard(actionID: swapId, messageID: swapMessage.id, dataVM: fixture.dataVM))

        let sundayKey = TrainingProgramState.dayKey(for: dateForWeekday(0))
        let saturdayKey = TrainingProgramState.dayKey(for: dateForWeekday(6))
        #expect(fixture.dataVM.trainingProgram.dayOverrides[sundayKey] == nil)
        #expect(fixture.dataVM.trainingProgram.dayOverrides[saturdayKey] == nil)
    }

    @Test func renameFocusPersistsOnOverriddenTrainingDay() throws {
        let fixture = try makeDynamicProgramFixture()
        let otherExercise = try #require(fixture.dataVM.globalExercises.dropFirst().first)
        let otherId = fixture.dataVM.createWorkout(name: "Override Day")
        var other = try #require(fixture.dataVM.workout(id: otherId))
        other.exercises = [
            WorkoutExercise(
                id: UUID(),
                exercise: otherExercise,
                recommendedSets: 4,
                recommendedReps: "10"
            )
        ]
        fixture.dataVM.updateWorkout(other)
        fixture.dataVM.setTrainingDayOverride(
            dayKey: TrainingProgramState.dayKey(for: dateForWeekday(1)),
            intent: .workout,
            planRef: .workout(otherId)
        )

        let viewModel = CoachChatViewModel()
        viewModel.bindLiveActionContext(currentVM: fixture.currentVM, displayUnit: .pounds)
        let message = CoachChatMessage(role: .assistant, text: "")
        viewModel.appendMessageForTesting(message)
        viewModel.ingestAssistantReplyForTesting(
            renameFocusReply(dayIndex: 1, label: "Upper"),
            messageID: message.id,
            dataVM: fixture.dataVM
        )
        let cardId = try #require(viewModel.messages.first?.actionCards.first?.id)
        #expect(viewModel.applyActionCard(actionID: cardId, messageID: message.id, dataVM: fixture.dataVM))

        let updated = CoachActionLiveStateAdapter.mutableState(dataVM: fixture.dataVM, currentVM: fixture.currentVM)
        #expect(updated.mesocycleDays.first(where: { $0.dayIndex == 1 })?.focusLabel == "Upper")
        #expect(fixture.dataVM.dynamicProgramState?.program.blocks.first?.weeklyTemplates.first?.focus == "Upper")
        #expect(fixture.dataVM.workout(id: otherId)?.exercises.first?.recommendedSets == 4)
        #expect(fixture.dataVM.workout(id: fixture.libraryId)?.exercises.first?.recommendedSets == 3)
    }

    @Test func volumeEditOnBusyOverriddenDayLeavesTemplateFocus() throws {
        let fixture = try makeDynamicProgramFixture()
        let otherExercise = try #require(fixture.dataVM.globalExercises.dropFirst().first)
        let otherId = fixture.dataVM.createWorkout(name: "Override Day")
        var other = try #require(fixture.dataVM.workout(id: otherId))
        other.exercises = [
            WorkoutExercise(
                id: UUID(),
                exercise: otherExercise,
                recommendedSets: 4,
                recommendedReps: "10"
            )
        ]
        fixture.dataVM.updateWorkout(other)

        let mondayKey = TrainingProgramState.dayKey(for: dateForWeekday(1))
        fixture.dataVM.setTrainingDayOverride(dayKey: mondayKey, intent: .workout, planRef: .workout(otherId))
        fixture.dataVM.setDynamicProgramBusyDay(dayKey: mondayKey, isBusy: true)

        let before = CoachActionLiveStateAdapter.mutableState(dataVM: fixture.dataVM, currentVM: fixture.currentVM)
        #expect(before.mesocycleDays.first(where: { $0.dayIndex == 1 })?.focusLabel == "Override Day")

        let viewModel = CoachChatViewModel()
        viewModel.bindLiveActionContext(currentVM: fixture.currentVM, displayUnit: .pounds)
        let message = CoachChatMessage(role: .assistant, text: "")
        viewModel.appendMessageForTesting(message)
        viewModel.ingestAssistantReplyForTesting(
            volumeReply(dayIndex: 1, setDelta: -1),
            messageID: message.id,
            dataVM: fixture.dataVM
        )
        let cardId = try #require(viewModel.messages.first?.actionCards.first?.id)
        #expect(viewModel.applyActionCard(actionID: cardId, messageID: message.id, dataVM: fixture.dataVM))

        #expect(fixture.dataVM.dynamicProgramState?.program.blocks.first?.weeklyTemplates.first?.focus == "Push")
        #expect(fixture.dataVM.workout(id: otherId)?.exercises.first?.recommendedSets == 3)
        #expect(fixture.dataVM.workout(id: fixture.libraryId)?.exercises.first?.recommendedSets == 3)
    }

    // MARK: - Fixtures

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
            mesocycleDays: [
                CoachActionMesocycleDaySnapshot(dayIndex: 1, dayName: "Mon", focusLabel: "Push"),
                CoachActionMesocycleDaySnapshot(dayIndex: 4, dayKey: "2026-12-17", dayName: "Thu", focusLabel: "Legs"),
                CoachActionMesocycleDaySnapshot(dayIndex: 5, dayName: "Fri", focusLabel: "Pull"),
            ],
            displayUnit: .pounds
        )
    }

    private func baseState() -> CoachActionMutableState {
        let ohp = CoachActionPrescription(
            exerciseId: ohpId,
            exerciseName: "Barbell OHP",
            sets: 3,
            reps: "10–12",
            targetWeightLb: 95,
            targetReps: 10
        )
        let bench = CoachActionPrescription(
            exerciseId: benchId,
            exerciseName: "Bench Press",
            sets: 3,
            reps: "8",
            targetWeightLb: 185,
            targetReps: 8
        )
        return CoachActionMutableState(
            activeSession: CoachActionSessionState(exercises: [ohp, bench]),
            todayWorkout: CoachActionSessionState(exercises: [ohp, bench]),
            template: CoachActionTemplateState(exercises: [ohp, bench]),
            mesocycleDays: [
                CoachActionMesocycleDayRecord(dayIndex: 1, dayName: "Mon", focusLabel: "Push"),
                CoachActionMesocycleDayRecord(dayIndex: 4, dayKey: "2026-12-17", dayName: "Thu", focusLabel: "Legs"),
                CoachActionMesocycleDayRecord(dayIndex: 5, dayName: "Fri", focusLabel: "Pull"),
            ],
            exerciseNamesById: [
                ohpId: "Barbell OHP",
                lateralId: "Seated DB Lateral Raise",
                benchId: "Bench Press",
            ]
        )
    }

    private func swapReply() -> String {
        """
        Swap the press.

        ```json
        {
          "schemaVersion": 1,
          "reply": "Swap the press.",
          "actions": [
            {
              "kind": "swap_exercise",
              "title": "Swap OHP",
              "detail": "Shoulder-friendly accessory",
              "payload": {
                "targetScope": "active_session",
                "fromExerciseId": "\(ohpId.uuidString)",
                "toExerciseId": "\(lateralId.uuidString)",
                "preservePrescription": true
              }
            }
          ]
        }
        ```
        """
    }

    private func adjustmentReply(applyToTemplate: Bool) -> String {
        """
        Ease the bench load.

        ```json
        {
          "schemaVersion": 1,
          "reply": "Ease the bench load.",
          "actions": [
            {
              "kind": "apply_session_adjustment",
              "title": "Adjust bench",
              "detail": "Last set RPE ran high",
              "payload": {
                "exerciseId": "\(benchId.uuidString)",
                "targetWeightLb": 165,
                "targetReps": 8,
                "targetSets": 2,
                "applyToTemplate": \(applyToTemplate),
                "reason": "Last set RPE ran high"
              }
            }
          ]
        }
        ```
        """
    }

    private func restDayReply() -> String {
        """
        Take Thursday off.

        ```json
        {
          "schemaVersion": 1,
          "reply": "Take Thursday off.",
          "actions": [
            {
              "kind": "edit_mesocycle_day",
              "title": "Rest Thursday",
              "detail": "Recover",
              "payload": {
                "dayIndex": 4,
                "operation": "set_rest_day"
              }
            }
          ]
        }
        ```
        """
    }

    private func swapDaysReply(dayIndex: Int, swapWithDayIndex: Int) -> String {
        """
        Move Monday to Friday.

        ```json
        {
          "schemaVersion": 1,
          "reply": "Move Monday to Friday.",
          "actions": [
            {
              "kind": "edit_mesocycle_day",
              "title": "Swap training days",
              "detail": "Train Friday instead.",
              "payload": {
                "dayIndex": \(dayIndex),
                "operation": "swap_days",
                "swapWithDayIndex": \(swapWithDayIndex)
              }
            }
          ]
        }
        ```
        """
    }

    private func renameFocusReply(dayIndex: Int, label: String) -> String {
        """
        Rename Monday.

        ```json
        {
          "schemaVersion": 1,
          "reply": "Rename Monday.",
          "actions": [
            {
              "kind": "edit_mesocycle_day",
              "title": "Rename Monday",
              "detail": "Call it Upper.",
              "payload": {
                "dayIndex": \(dayIndex),
                "operation": "rename_focus",
                "newFocusLabel": "\(label)"
              }
            }
          ]
        }
        ```
        """
    }

    private func volumeReply(dayIndex: Int, setDelta: Int) -> String {
        """
        Drop a set on the moved day.

        ```json
        {
          "schemaVersion": 1,
          "reply": "Drop a set on the moved day.",
          "actions": [
            {
              "kind": "edit_mesocycle_day",
              "title": "Reduce Friday volume",
              "detail": "Keep the session shorter.",
              "payload": {
                "dayIndex": \(dayIndex),
                "operation": "adjust_volume",
                "setDelta": \(setDelta)
              }
            }
          ]
        }
        ```
        """
    }

    private func liveAdjustmentReply(exerciseId: UUID, weight: Double, sets: Int) -> String {
        """
        Ease the working sets.

        ```json
        {
          "schemaVersion": 1,
          "reply": "Ease the working sets.",
          "actions": [
            {
              "kind": "apply_session_adjustment",
              "title": "Adjust working sets",
              "detail": "Keep the library template unchanged.",
              "payload": {
                "exerciseId": "\(exerciseId.uuidString)",
                "targetWeightLb": \(weight),
                "targetReps": 8,
                "targetSets": \(sets),
                "reason": "Last set RPE ran high"
              }
            }
          ]
        }
        ```
        """
    }

    private struct LiveFixture {
        let dataVM: DataManager
        let currentVM: CurrentWorkoutSessionViewModel
        let libraryId: UUID
        let exerciseId: UUID
        let adjustedWeight: Double
    }

    private func makeLiveFixture(startSession: Bool = true) throws -> LiveFixture {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        let dataVM = DataManager(modelContainer: container)
        dataVM.eraseAllAppData(createSafetyBackup: false)

        let exercise = try #require(dataVM.globalExercises.first)
        let libraryId = dataVM.createWorkout(name: "Push A")
        var workout = try #require(dataVM.workout(id: libraryId))
        workout.exercises = [
            WorkoutExercise(
                id: UUID(),
                exercise: exercise,
                recommendedSets: 3,
                recommendedReps: "8"
            )
        ]
        dataVM.updateWorkout(workout)
        workout = try #require(dataVM.workout(id: libraryId))

        let currentVM = CurrentWorkoutSessionViewModel(dataManager: dataVM)
        if startSession {
            currentVM.startWorkout(workout, sessionPlanOrigin: .workout(libraryId))
            if var session = currentVM.currentSession {
                let logged = LoggedSet(
                    id: UUID(),
                    weight: 100,
                    reps: 8,
                    restTime: 90,
                    timestamp: Date(),
                    setType: .working
                )
                session.exerciseLogs[0].loggedSets = [logged]
                currentVM.replaceCurrentSessionForCoachAction(session)
            }
        }

        return LiveFixture(
            dataVM: dataVM,
            currentVM: currentVM,
            libraryId: libraryId,
            exerciseId: exercise.id,
            adjustedWeight: 110
        )
    }

    private struct DynamicProgramFixture {
        let dataVM: DataManager
        let currentVM: CurrentWorkoutSessionViewModel
        let libraryId: UUID
        let exerciseId: UUID
    }

    private struct TwoDayDynamicProgramFixture {
        let dataVM: DataManager
        let currentVM: CurrentWorkoutSessionViewModel
        let mondayWorkoutId: UUID
        let wednesdayWorkoutId: UUID
    }

    private func freezePastTrainingDaysIfNeeded(_ fixture: TwoDayDynamicProgramFixture) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        var program = fixture.dataVM.trainingProgram
        for dayIndex in [1, 3] {
            let date = dateForWeekday(dayIndex)
            guard calendar.startOfDay(for: date) < today else { continue }
            let key = TrainingProgramState.dayKey(for: date, calendar: calendar)
            let workoutId = dayIndex == 1 ? fixture.mondayWorkoutId : fixture.wednesdayWorkoutId
            program.frozenCalendarDays[key] = FrozenPlanDay(resolved: .workout(.workout(workoutId)))
        }
        fixture.dataVM.trainingProgram = program
    }

    private func dateForWeekday(_ dayIndex: Int) -> Date {
        let calendar = Calendar.current
        let start = calendar.dateInterval(of: .weekOfYear, for: Date())?.start ?? calendar.startOfDay(for: Date())
        for offset in 0..<7 {
            let candidate = calendar.date(byAdding: .day, value: offset, to: start) ?? start
            if calendar.component(.weekday, from: candidate) - 1 == dayIndex {
                return candidate
            }
        }
        return calendar.startOfDay(for: Date())
    }

    private func makeDynamicProgramFixture() throws -> DynamicProgramFixture {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        let dataVM = DataManager(modelContainer: container)
        dataVM.eraseAllAppData(createSafetyBackup: false)

        let exercise = try #require(dataVM.globalExercises.first)
        let libraryId = dataVM.createWorkout(name: "Push A")
        var workout = try #require(dataVM.workout(id: libraryId))
        workout.exercises = [
            WorkoutExercise(
                id: UUID(),
                exercise: exercise,
                recommendedSets: 3,
                recommendedReps: "8"
            )
        ]
        dataVM.updateWorkout(workout)

        let templateId = UUID()
        let template = BlockWeeklyTemplate(
            id: templateId,
            dayName: "Push",
            focus: "Push",
            slots: [
                SplitBuilderEditableSlot(
                    label: "Main",
                    targetMuscleNames: [MuscleGroup.chest.rawValue],
                    sets: 3,
                    reps: "8",
                    suggestedExerciseName: exercise.name,
                    suggestedExerciseOverrideId: exercise.id
                )
            ]
        )
        let calendar = Calendar.current
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: Date())?.start ?? calendar.startOfDay(for: Date())
        let program = DynamicProgram(
            name: "Coach Test",
            blocks: [
                ProgramBlock(
                    name: "Block",
                    focus: BlockFocus(kind: .hypertrophy),
                    durationWeeks: 8,
                    weeklyTemplates: [template]
                )
            ],
            defaultSessionsPerWeek: 1,
            preferredWeekdays: [2],
            busyDayPolicy: .skip
        )
        dataVM.setDynamicProgramState(
            DynamicProgramState(
                program: program,
                anchorDate: weekStart,
                materializedTemplateWorkoutIds: [templateId: libraryId]
            )
        )

        return DynamicProgramFixture(
            dataVM: dataVM,
            currentVM: CurrentWorkoutSessionViewModel(dataManager: dataVM),
            libraryId: libraryId,
            exerciseId: exercise.id
        )
    }

    private func makeTwoDayDynamicProgramFixture() throws -> TwoDayDynamicProgramFixture {
        let schema = Schema(versionedSchema: FitLogSchemaV6.self)
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        let dataVM = DataManager(modelContainer: container)
        dataVM.eraseAllAppData(createSafetyBackup: false)

        let exercise = try #require(dataVM.globalExercises.first)
        func makeWorkout(named name: String) throws -> UUID {
            let id = dataVM.createWorkout(name: name)
            var workout = try #require(dataVM.workout(id: id))
            workout.exercises = [
                WorkoutExercise(
                    id: UUID(),
                    exercise: exercise,
                    recommendedSets: 3,
                    recommendedReps: "8"
                )
            ]
            dataVM.updateWorkout(workout)
            return id
        }

        let mondayWorkoutId = try makeWorkout(named: "Push A")
        let wednesdayWorkoutId = try makeWorkout(named: "Push B")
        let mondayTemplateId = UUID()
        let wednesdayTemplateId = UUID()
        let slot = SplitBuilderEditableSlot(
            label: "Main",
            targetMuscleNames: [MuscleGroup.chest.rawValue],
            sets: 3,
            reps: "8",
            suggestedExerciseName: exercise.name,
            suggestedExerciseOverrideId: exercise.id
        )
        let calendar = Calendar.current
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: Date())?.start ?? calendar.startOfDay(for: Date())
        dataVM.setDynamicProgramState(
            DynamicProgramState(
                program: DynamicProgram(
                    name: "Coach Two Day",
                    blocks: [
                        ProgramBlock(
                            name: "Block",
                            focus: BlockFocus(kind: .hypertrophy),
                            durationWeeks: 8,
                            weeklyTemplates: [
                                BlockWeeklyTemplate(id: mondayTemplateId, dayName: "Push A", focus: "Push", slots: [slot]),
                                BlockWeeklyTemplate(id: wednesdayTemplateId, dayName: "Push B", focus: "Push", slots: [slot]),
                            ]
                        )
                    ],
                    defaultSessionsPerWeek: 2,
                    preferredWeekdays: [2, 4],
                    busyDayPolicy: .skip
                ),
                anchorDate: weekStart,
                materializedTemplateWorkoutIds: [
                    mondayTemplateId: mondayWorkoutId,
                    wednesdayTemplateId: wednesdayWorkoutId,
                ]
            )
        )

        return TwoDayDynamicProgramFixture(
            dataVM: dataVM,
            currentVM: CurrentWorkoutSessionViewModel(dataManager: dataVM),
            mondayWorkoutId: mondayWorkoutId,
            wednesdayWorkoutId: wednesdayWorkoutId
        )
    }
}

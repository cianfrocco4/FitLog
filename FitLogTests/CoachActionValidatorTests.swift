//
//  CoachActionValidatorTests.swift
//  FitLogTests
//

import Foundation
import Testing
@testable import FitLog

struct CoachActionValidatorTests {
    private let ohpId = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    private let lateralId = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
    private let benchId = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!
    private let unknownId = UUID(uuidString: "99999999-9999-9999-9999-999999999999")!

    @Test func validSwapProducesBeforeAfterPill() {
        let proposal = swapProposal()
        let outcome = CoachActionValidator.validate(proposal, context: readyContext())
        guard case .accepted(let card) = outcome else {
            Issue.record("Expected accepted swap")
            return
        }
        #expect(card.state == .ready)
        #expect(card.diff?.compactPill == "Barbell OHP → Seated DB Lateral Raise (3 × 10–12)")
        #expect(card.applyToTemplate == false)
    }

    @Test func validAdjustmentProducesLoadPill() {
        let proposal = adjustmentProposal(weight: 165, reps: 8, sets: 2)
        let outcome = CoachActionValidator.validate(proposal, context: readyContext())
        guard case .accepted(let card) = outcome else {
            Issue.record("Expected accepted adjustment")
            return
        }
        #expect(card.diff?.compactPill == "185 lb × 8 (3 sets) → 165 lb × 8 (2 sets)")
        guard case .applySessionAdjustment(let payload) = card.payload else {
            Issue.record("Expected adjustment payload")
            return
        }
        #expect(payload.targetWeightLb == 165)
    }

    @Test func validRestDayPill() {
        let proposal = CoachActionProposal(
            title: "Rest Thursday",
            detail: "Recover",
            payload: .editMesocycleDay(
                EditMesocycleDayPayload(dayIndex: 4, operation: .setRestDay)
            )
        )
        let outcome = CoachActionValidator.validate(proposal, context: readyContext())
        guard case .accepted(let card) = outcome else {
            Issue.record("Expected accepted rest day")
            return
        }
        #expect(card.diff?.compactPill == "Thu: Legs → Rest Day")
    }

    @Test func rejectsUnverifiedExerciseIds() {
        let swap = swapProposal(to: unknownId)
        guard case .rejected(let swapRejection) = CoachActionValidator.validate(swap, context: readyContext()) else {
            Issue.record("Expected unverified toExerciseId rejection")
            return
        }
        #expect(swapRejection.reason == .unverifiedExercise)

        let adjustment = adjustmentProposal(exerciseId: unknownId, weight: 135, reps: 8, sets: 3)
        guard case .rejected(let adjustmentRejection) = CoachActionValidator.validate(adjustment, context: readyContext()) else {
            Issue.record("Expected unverified exerciseId rejection")
            return
        }
        #expect(adjustmentRejection.reason == .unverifiedExercise)
    }

    @Test func rejectsSameExerciseSwap() {
        let proposal = swapProposal(from: ohpId, to: ohpId)
        guard case .rejected(let rejection) = CoachActionValidator.validate(proposal, context: readyContext()) else {
            Issue.record("Expected same-exercise rejection")
            return
        }
        #expect(rejection.reason == .sameExerciseSwap)
    }

    @Test func rejectsOutOfRangeNumericFields() {
        let sets = swapProposal(recommendedSets: 11, preserve: false)
        #expect(rejectionReason(sets) == .outOfRange)

        let reps = adjustmentProposal(weight: 165, reps: 51, sets: 3)
        #expect(rejectionReason(reps) == .outOfRange)

        let rpe = adjustmentProposal(weight: nil, reps: 8, sets: 3, rpe: 10.5)
        #expect(rejectionReason(rpe) == .outOfRange)

        let multiplier = mesocycleProposal(
            EditMesocycleDayPayload(dayIndex: 1, operation: .adjustVolume, volumeMultiplier: 1.5)
        )
        #expect(rejectionReason(multiplier) == .outOfRange)

        let nanMultiplier = mesocycleProposal(
            EditMesocycleDayPayload(dayIndex: 1, operation: .adjustVolume, volumeMultiplier: .nan)
        )
        #expect(rejectionReason(nanMultiplier) == .outOfRange)

        let delta = mesocycleProposal(
            EditMesocycleDayPayload(dayIndex: 1, operation: .adjustVolume, setDelta: 3)
        )
        #expect(rejectionReason(delta) == .outOfRange)

        let dayIndex = mesocycleProposal(
            EditMesocycleDayPayload(dayIndex: 7, operation: .setRestDay)
        )
        #expect(rejectionReason(dayIndex) == .outOfRange)

        let swapIndex = mesocycleProposal(
            EditMesocycleDayPayload(dayIndex: 1, operation: .swapDays, swapWithDayIndex: 9)
        )
        #expect(rejectionReason(swapIndex) == .outOfRange)
    }

    @Test func rejectsInvalidCalendarDate() {
        let proposal = mesocycleProposal(
            EditMesocycleDayPayload(dayKey: "2026-02-31", operation: .setRestDay)
        )
        #expect(rejectionReason(proposal) == .invalidDayKey)
        #expect(CoachActionPOSIX.isValidISODayKey("2026-02-31") == false)
        #expect(CoachActionPOSIX.isValidISODayKey("2026-02-28") == true)
    }

    @Test func rejectsUnsafeLoadsAndJumps() {
        #expect(rejectionReason(adjustmentProposal(weight: -10, reps: 8, sets: 3)) == .unsafeLoadJump)
        #expect(rejectionReason(adjustmentProposal(weight: 0, reps: 8, sets: 3)) == .unsafeLoadJump)
        #expect(rejectionReason(adjustmentProposal(weight: .nan, reps: 8, sets: 3)) == .unsafeLoadJump)
        #expect(rejectionReason(adjustmentProposal(weight: 1501, reps: 8, sets: 3)) == .unsafeLoadJump)

        // 185 → 235 is +50 lb and >25%.
        #expect(rejectionReason(adjustmentProposal(weight: 235, reps: 8, sets: 3)) == .unsafeLoadJump)
        // 185 → 232.5 is +47.5 lb but >25%.
        #expect(rejectionReason(adjustmentProposal(weight: 232.5, reps: 8, sets: 3)) == .unsafeLoadJump)
        // 400 lb working weight: +55 lb is <25% but >50 lb.
        var heavy = readyContext()
        heavy.activeSessionExercises = [
            CoachActionExerciseSnapshot(
                exerciseId: benchId,
                name: "Bench Press",
                workingWeightLb: 400,
                reps: 5,
                sets: 3,
                recommendedReps: "5"
            )
        ]
        let heavyJump = adjustmentProposal(weight: 455, reps: 5, sets: 3)
        guard case .rejected(let heavyRejection) = CoachActionValidator.validate(heavyJump, context: heavy) else {
            Issue.record("Expected >50 lb jump rejection")
            return
        }
        #expect(heavyRejection.reason == .unsafeLoadJump)

        // 185 → 100 is >40% decrease.
        #expect(rejectionReason(adjustmentProposal(weight: 100, reps: 8, sets: 3)) == .unsafeLoadJump)
    }

    @Test func disabledWhenPrerequisitesAreMissing() {
        var noSession = readyContext()
        noSession.activeSessionExercises = nil
        noSession.todayWorkoutExercises = nil
        let swap = CoachActionValidator.validate(swapProposal(), context: noSession)
        guard case .accepted(let swapCard) = swap else {
            Issue.record("Missing session should disable, not reject, a catalog-valid swap")
            return
        }
        #expect(swapCard.state == .disabled(reason: "Start a workout to apply"))

        let adjustment = CoachActionValidator.validate(adjustmentProposal(weight: 165, reps: 8, sets: 2), context: noSession)
        guard case .accepted(let adjustmentCard) = adjustment else {
            Issue.record("Missing session should disable adjustment")
            return
        }
        #expect(adjustmentCard.state == .disabled(reason: "Start a workout to apply"))

        var noProgram = readyContext()
        noProgram.mesocycleDays = nil
        let rest = mesocycleProposal(EditMesocycleDayPayload(dayIndex: 4, operation: .setRestDay))
        guard case .accepted(let restCard) = CoachActionValidator.validate(rest, context: noProgram) else {
            Issue.record("Missing program should disable mesocycle edits")
            return
        }
        #expect(restCard.state == .disabled(reason: "Create an active program to apply"))
    }

    @Test func rejectsMissingProgramDayKeyAndFromExerciseNotInSession() {
        let missingKey = CoachActionProposal(
            title: "Swap program day",
            detail: "",
            payload: .swapExercise(
                SwapExercisePayload(
                    targetScope: .programDay,
                    fromExerciseId: ohpId,
                    toExerciseId: lateralId
                )
            )
        )
        #expect(rejectionReason(missingKey) == .missingProgramDayKey)

        var context = readyContext()
        context.activeSessionExercises = [
            CoachActionExerciseSnapshot(exerciseId: benchId, name: "Bench Press", workingWeightLb: 185, reps: 8, sets: 3)
        ]
        #expect(rejectionReason(swapProposal(), context: context) == .exerciseNotInTarget)
    }

    @Test func rejectsSwapDaysWhenDestinationDayIsMissing() {
        let proposal = mesocycleProposal(
            EditMesocycleDayPayload(dayIndex: 1, operation: .swapDays, swapWithDayIndex: 6)
        )
        #expect(rejectionReason(proposal) == .invalidField)
    }

    @Test func rejectsUnsupportedSchemaVersion() {
        var proposal = swapProposal()
        proposal.schemaVersion = 2
        #expect(rejectionReason(proposal) == .unsupportedSchemaVersion)
    }

    // MARK: - Fixtures

    private func rejectionReason(
        _ proposal: CoachActionProposal,
        context: CoachActionValidationContext? = nil
    ) -> CoachActionRejectionReason? {
        switch CoachActionValidator.validate(proposal, context: context ?? readyContext()) {
        case .accepted:
            return nil
        case .rejected(let rejection):
            return rejection.reason
        }
    }

    private func swapProposal(
        from: UUID? = nil,
        to: UUID? = nil,
        recommendedSets: Int? = nil,
        preserve: Bool = true
    ) -> CoachActionProposal {
        CoachActionProposal(
            title: "Swap OHP",
            detail: "Shoulder-friendly",
            payload: .swapExercise(
                SwapExercisePayload(
                    targetScope: .activeSession,
                    fromExerciseId: from ?? ohpId,
                    toExerciseId: to ?? lateralId,
                    preservePrescription: preserve,
                    recommendedSets: recommendedSets
                )
            )
        )
    }

    private func adjustmentProposal(
        exerciseId: UUID? = nil,
        weight: Double?,
        reps: Int?,
        sets: Int?,
        rpe: Double? = nil
    ) -> CoachActionProposal {
        CoachActionProposal(
            title: "Adjust bench",
            detail: "Ease load",
            payload: .applySessionAdjustment(
                ApplySessionAdjustmentPayload(
                    exerciseId: exerciseId ?? benchId,
                    targetWeightLb: weight,
                    targetReps: reps,
                    targetSets: sets,
                    targetRPE: rpe,
                    reason: "Last set RPE ran high"
                )
            )
        )
    }

    private func mesocycleProposal(_ payload: EditMesocycleDayPayload) -> CoachActionProposal {
        CoachActionProposal(title: "Edit day", detail: "", payload: .editMesocycleDay(payload))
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

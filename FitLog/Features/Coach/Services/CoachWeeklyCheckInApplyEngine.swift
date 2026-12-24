//
//  CoachWeeklyCheckInApplyEngine.swift
//  FitLog
//
//  Applies a weekly check-in proposal to value-type Coach action state.
//  Nothing mutates until Apply. Session adjustments can land on the next
//  program day when no workout is in progress.
//

import Foundation

enum CoachWeeklyCheckInApplyEngine {
    /// Returns nil when the card is not ready or the mutation would be a no-op.
    static func apply(
        _ card: ValidatedCoachActionCard,
        to state: CoachActionMutableState
    ) -> CoachActionMutableState? {
        guard case .ready = card.state else { return nil }
        if case .navigation = card.payload { return nil }

        var applier = CoachActionApplier()
        var next = applier.apply(card, to: state)

        if next == state, case .applySessionAdjustment(let payload) = card.payload {
            next = applyAdjustmentToProgram(payload, in: state)
        }

        if next == state, case .swapExercise(let payload) = card.payload, payload.targetScope == .programDay {
            return nil
        }

        guard next != state else { return nil }
        return next
    }

    private static func applyAdjustmentToProgram(
        _ payload: ApplySessionAdjustmentPayload,
        in state: CoachActionMutableState
    ) -> CoachActionMutableState {
        var next = state
        var didChange = false
        for dayIndex in next.mesocycleDays.indices {
            guard !next.mesocycleDays[dayIndex].isRestDay else { continue }
            guard let exerciseIndex = next.mesocycleDays[dayIndex].exercises.firstIndex(where: {
                $0.exerciseId == payload.exerciseId
            }) else { continue }
            var row = next.mesocycleDays[dayIndex].exercises[exerciseIndex]
            if let weight = payload.targetWeightLb {
                row.targetWeightLb = weight
            }
            if let reps = payload.targetReps {
                row.targetReps = reps
                row.reps = String(reps)
            }
            if let sets = payload.targetSets {
                row.sets = sets
            }
            if let rpe = payload.targetRPE {
                row.targetRPE = rpe
            }
            next.mesocycleDays[dayIndex].exercises[exerciseIndex] = row
            didChange = true
            break
        }
        return didChange ? next : state
    }
}

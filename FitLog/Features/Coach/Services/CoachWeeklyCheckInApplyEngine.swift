//
//  CoachWeeklyCheckInApplyEngine.swift
//  FitLog
//
//  Applies a weekly check-in proposal to value-type Coach action state.
//  Nothing mutates until Apply. Session adjustments land on the previewed
//  program day, even when a workout is already in progress.
//

import Foundation

enum CoachWeeklyCheckInApplyEngine {
    /// Returns nil when the card is not ready or the mutation would be a no-op.
    static func apply(
        _ card: ValidatedCoachActionCard,
        to state: CoachActionMutableState,
        targetDayKey: String? = nil
    ) -> CoachActionMutableState? {
        guard case .ready = card.state else { return nil }
        if case .navigation = card.payload { return nil }

        if case .applySessionAdjustment(let payload) = card.payload {
            return applySessionAdjustment(payload, to: state, targetDayKey: targetDayKey)
        }

        var applier = CoachActionApplier()
        let next = applier.apply(card, to: state)

        if next == state, case .swapExercise(let payload) = card.payload, payload.targetScope == .programDay {
            return nil
        }

        guard next != state else { return nil }
        return next
    }

    private static func applySessionAdjustment(
        _ payload: ApplySessionAdjustmentPayload,
        to state: CoachActionMutableState,
        targetDayKey: String?
    ) -> CoachActionMutableState? {
        var next = applyAdjustmentToProgram(payload, in: state, targetDayKey: targetDayKey)
        if let targetDayKey, !targetDayKey.isEmpty, next == state {
            return nil
        }
        if var session = next.activeSession,
           session.exercises.contains(where: { $0.exerciseId == payload.exerciseId }) {
            session.exercises = session.exercises.map { row in
                guard row.exerciseId == payload.exerciseId else { return row }
                return adjusted(row, with: payload)
            }
            next.activeSession = session
        }
        guard next != state else { return nil }
        return next
    }

    private static func applyAdjustmentToProgram(
        _ payload: ApplySessionAdjustmentPayload,
        in state: CoachActionMutableState,
        targetDayKey: String?
    ) -> CoachActionMutableState {
        var next = state
        let dayIndices: [Int]
        if let targetDayKey, !targetDayKey.isEmpty {
            guard let index = next.mesocycleDays.firstIndex(where: { $0.dayKey == targetDayKey }) else {
                return state
            }
            dayIndices = [index]
        } else {
            dayIndices = next.mesocycleDays.indices.filter { !next.mesocycleDays[$0].isRestDay }
        }

        for dayIndex in dayIndices {
            guard !next.mesocycleDays[dayIndex].isRestDay else { continue }
            guard let exerciseIndex = next.mesocycleDays[dayIndex].exercises.firstIndex(where: {
                $0.exerciseId == payload.exerciseId
            }) else { continue }
            next.mesocycleDays[dayIndex].exercises[exerciseIndex] = adjusted(
                next.mesocycleDays[dayIndex].exercises[exerciseIndex],
                with: payload
            )
            return next
        }
        return state
    }

    private static func adjusted(
        _ row: CoachActionPrescription,
        with payload: ApplySessionAdjustmentPayload
    ) -> CoachActionPrescription {
        var next = row
        if let weight = payload.targetWeightLb {
            next.targetWeightLb = weight
        }
        if let reps = payload.targetReps {
            next.targetReps = reps
            next.reps = String(reps)
        }
        if let sets = payload.targetSets {
            next.sets = sets
        }
        if let rpe = payload.targetRPE {
            next.targetRPE = rpe
        }
        return next
    }
}

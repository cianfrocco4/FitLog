//
//  CoachActionApplier.swift
//  FitLog
//
//  Deterministic apply + one-tap Undo over value-type Coach action state.
//  No SwiftData, store façade, or MainActor UI dependency.
//

import Foundation

struct CoachActionApplier: Sendable {
    private(set) var snapshotsByActionId: [UUID: CoachActionUndoSnapshot]
    /// Apply order so Undo is last-in, first-out and cannot clobber later cards.
    private(set) var appliedActionIds: [UUID]

    init(
        snapshotsByActionId: [UUID: CoachActionUndoSnapshot] = [:],
        appliedActionIds: [UUID] = []
    ) {
        self.snapshotsByActionId = snapshotsByActionId
        self.appliedActionIds = appliedActionIds
    }

    /// Applies a validated card after capturing an immutable undo snapshot keyed by `action.id`.
    /// Re-applying the same id is a no-op (idempotent). Disabled cards are ignored.
    @discardableResult
    mutating func apply(
        _ card: ValidatedCoachActionCard,
        to state: CoachActionMutableState
    ) -> CoachActionMutableState {
        if snapshotsByActionId[card.id] != nil {
            return state
        }
        guard card.state == .ready else {
            return state
        }

        // Navigation cards do not mutate domain state, so they must not enter
        // the Undo stack or they would block undoing the preceding mutation.
        if case .navigation = card.payload {
            return state
        }

        snapshotsByActionId[card.id] = CoachActionUndoSnapshot(actionId: card.id, previousState: state)
        appliedActionIds.append(card.id)
        var next = state

        switch card.payload {
        case .navigation:
            break
        case .swapExercise(let payload):
            applySwap(payload, applyToTemplate: card.applyToTemplate, to: &next)
        case .editMesocycleDay(let payload):
            applyMesocycle(payload, applyToTemplate: card.applyToTemplate, to: &next)
        case .applySessionAdjustment(let payload):
            applyAdjustment(payload, applyToTemplate: card.applyToTemplate, to: &next)
        }

        return next
    }

    /// Restores the exact prior state captured for `actionId`.
    /// Only the most recently applied card can be undone, so later edits stay intact.
    /// Missing snapshots or a non-latest id leave state unchanged.
    @discardableResult
    mutating func undo(
        _ actionId: UUID,
        in state: CoachActionMutableState
    ) -> CoachActionMutableState {
        guard appliedActionIds.last == actionId,
              let snapshot = snapshotsByActionId.removeValue(forKey: actionId)
        else {
            return state
        }
        appliedActionIds.removeLast()
        return snapshot.previousState
    }

    func snapshot(for actionId: UUID) -> CoachActionUndoSnapshot? {
        snapshotsByActionId[actionId]
    }

    // MARK: - swap_exercise

    private func applySwap(
        _ payload: SwapExercisePayload,
        applyToTemplate: Bool,
        to state: inout CoachActionMutableState
    ) {
        switch payload.targetScope {
        case .activeSession:
            if var session = state.activeSession {
                swap(payload, in: &session.exercises, names: state.exerciseNamesById)
                state.activeSession = session
            }
        case .todayWorkout:
            if var today = state.todayWorkout {
                swap(payload, in: &today.exercises, names: state.exerciseNamesById)
                state.todayWorkout = today
            } else if var session = state.activeSession {
                swap(payload, in: &session.exercises, names: state.exerciseNamesById)
                state.activeSession = session
            }
        case .programDay:
            if let key = payload.programDayKey,
               let index = state.mesocycleDays.firstIndex(where: { $0.dayKey == key }) {
                swap(payload, in: &state.mesocycleDays[index].exercises, names: state.exerciseNamesById)
            }
        }

        if applyToTemplate, var template = state.template {
            swap(payload, in: &template.exercises, names: state.exerciseNamesById)
            state.template = template
        }
    }

    private func swap(
        _ payload: SwapExercisePayload,
        in exercises: inout [CoachActionPrescription],
        names: [UUID: String]
    ) {
        guard let index = exercises.firstIndex(where: { $0.exerciseId == payload.fromExerciseId }) else {
            return
        }
        var row = exercises[index]
        row.exerciseId = payload.toExerciseId
        row.exerciseName = names[payload.toExerciseId] ?? row.exerciseName
        if !payload.preservePrescription {
            if let sets = payload.recommendedSets {
                row.sets = sets
            }
            if let reps = payload.recommendedReps?.trimmingCharacters(in: .whitespacesAndNewlines), !reps.isEmpty {
                row.reps = reps
                row.targetReps = Int(reps)
            }
        }
        exercises[index] = row
    }

    // MARK: - apply_session_adjustment

    private func applyAdjustment(
        _ payload: ApplySessionAdjustmentPayload,
        applyToTemplate: Bool,
        to state: inout CoachActionMutableState
    ) {
        if var session = state.activeSession {
            adjust(payload, in: &session.exercises)
            state.activeSession = session
        }
        if applyToTemplate, var template = state.template {
            adjust(payload, in: &template.exercises)
            state.template = template
        }
    }

    private func adjust(
        _ payload: ApplySessionAdjustmentPayload,
        in exercises: inout [CoachActionPrescription]
    ) {
        guard let index = exercises.firstIndex(where: { $0.exerciseId == payload.exerciseId }) else {
            return
        }
        var row = exercises[index]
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
        exercises[index] = row
    }

    // MARK: - edit_mesocycle_day

    private func applyMesocycle(
        _ payload: EditMesocycleDayPayload,
        applyToTemplate: Bool,
        to state: inout CoachActionMutableState
    ) {
        guard let index = mesocycleIndex(for: payload, in: state.mesocycleDays) else {
            return
        }

        switch payload.operation {
        case .renameFocus:
            if let label = payload.newFocusLabel?.trimmingCharacters(in: .whitespacesAndNewlines), !label.isEmpty {
                state.mesocycleDays[index].focusLabel = label
                state.mesocycleDays[index].isRestDay = false
            }
        case .setRestDay:
            state.mesocycleDays[index].isRestDay = true
            state.mesocycleDays[index].focusLabel = "Rest Day"
        case .adjustVolume:
            state.mesocycleDays[index].exercises = state.mesocycleDays[index].exercises.map { row in
                var next = row
                next.sets = adjustedSets(current: row.sets, payload: payload)
                return next
            }
        case .swapDays:
            guard let otherIndexValue = payload.swapWithDayIndex,
                  let other = state.mesocycleDays.firstIndex(where: { $0.dayIndex == otherIndexValue }),
                  other != index
            else { return }
            swapDayContents(at: index, with: other, in: &state.mesocycleDays)
        }

        if applyToTemplate, var template = state.template, payload.operation == .adjustVolume {
            template.exercises = template.exercises.map { row in
                var next = row
                next.sets = adjustedSets(current: row.sets, payload: payload)
                return next
            }
            state.template = template
        }
    }

    private func mesocycleIndex(
        for payload: EditMesocycleDayPayload,
        in days: [CoachActionMesocycleDayRecord]
    ) -> Int? {
        if let key = payload.dayKey?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty,
           let index = days.firstIndex(where: { $0.dayKey == key }) {
            return index
        }
        if let dayIndex = payload.dayIndex {
            return days.firstIndex(where: { $0.dayIndex == dayIndex })
        }
        return nil
    }

    private func adjustedSets(current: Int, payload: EditMesocycleDayPayload) -> Int {
        if let delta = payload.setDelta {
            return max(1, current + delta)
        }
        if let multiplier = payload.volumeMultiplier, multiplier.isFinite {
            let scaled = Int((Double(current) * multiplier).rounded())
            return max(1, scaled)
        }
        return max(1, current)
    }

    /// Swaps training content while keeping each slot's `dayIndex`, `dayKey`, and `dayName`.
    private func swapDayContents(
        at lhs: Int,
        with rhs: Int,
        in days: inout [CoachActionMesocycleDayRecord]
    ) {
        let leftFocus = days[lhs].focusLabel
        let leftRest = days[lhs].isRestDay
        let leftExercises = days[lhs].exercises

        days[lhs].focusLabel = days[rhs].focusLabel
        days[lhs].isRestDay = days[rhs].isRestDay
        days[lhs].exercises = days[rhs].exercises

        days[rhs].focusLabel = leftFocus
        days[rhs].isRestDay = leftRest
        days[rhs].exercises = leftExercises
    }
}

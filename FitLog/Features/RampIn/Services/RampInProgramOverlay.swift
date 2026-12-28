//
//  RampInProgramOverlay.swift
//  FitLog
//
//  Non-destructive Week-1 Ramp-in volume framing. Saved programs keep full
//  programmed sets; overlays return a trimmed copy or session view.
//

import Foundation

enum RampInProgramOverlay {
    /// Returns a copy with Week-1 / first-block strength slots trimmed.
    /// The input program is never mutated.
    static func preview(
        _ program: DynamicProgram,
        envelope: RampInEnvelopeV1
    ) -> DynamicProgram {
        guard envelope.isActive else { return program }
        var copy = program
        copy.blocks = program.blocks.enumerated().map { index, block in
            guard index == 0 else { return block }
            return trimmedBlock(block, envelope: envelope)
        }
        return copy
    }

    /// Deterministic framing used by both local/template and AI builders.
    static func framedProgram(
        _ program: DynamicProgram,
        envelope: RampInEnvelopeV1 = RampInRuntime.currentEnvelope()
    ) -> DynamicProgram {
        preview(program, envelope: envelope)
    }

    static func apply(to workout: inout Workout, envelope: RampInEnvelopeV1) {
        guard envelope.isActive else { return }
        for index in workout.exercises.indices {
            if workout.exercises[index].cardioPrescription != nil { continue }
            let programmed = max(1, workout.exercises[index].recommendedSets)
            workout.exercises[index].recommendedSets = RampInCueMath.trimmedWorkingSets(
                programmedSets: programmed,
                completedSessions: envelope.completedSessions,
                plannedSessions: envelope.sessionCount.rawValue
            )
        }
    }

    /// Applies the same session overlay used by `startWorkout` to a repeated session.
    /// Restores library programmed volume first so an already-ramped snapshot is not trimmed twice.
    static func applyRepeatSessionOverlay(
        to session: inout WorkoutSession,
        programmedWorkout: Workout? = nil,
        envelope: RampInEnvelopeV1
    ) {
        guard envelope.isActive else { return }
        restoreProgrammedRecommendedSets(from: programmedWorkout, onto: &session)
        apply(to: &session.workout, envelope: envelope)
        syncRepeatedLogs(with: session.workout, onto: &session)
    }

    private static func restoreProgrammedRecommendedSets(
        from programmedWorkout: Workout?,
        onto session: inout WorkoutSession
    ) {
        guard let programmedWorkout else { return }
        for index in session.workout.exercises.indices {
            let current = session.workout.exercises[index]
            guard current.cardioPrescription == nil else { continue }
            guard let match = matchingProgrammedExercise(current, in: programmedWorkout) else { continue }
            session.workout.exercises[index].recommendedSets = max(
                current.recommendedSets,
                match.recommendedSets
            )
        }
        for index in session.exerciseLogs.indices {
            let current = session.exerciseLogs[index].workoutExercise
            guard current.cardioPrescription == nil else { continue }
            guard let match = matchingProgrammedExercise(current, in: programmedWorkout) else { continue }
            session.exerciseLogs[index].workoutExercise.recommendedSets = max(
                current.recommendedSets,
                match.recommendedSets
            )
        }
    }

    private static func matchingProgrammedExercise(
        _ exercise: WorkoutExercise,
        in workout: Workout
    ) -> WorkoutExercise? {
        if let match = workout.exercises.first(where: { $0.id == exercise.id }) {
            return match
        }
        guard let exerciseId = exercise.exerciseId else { return nil }
        return workout.exercises.first(where: { $0.exerciseId == exerciseId })
    }

    private static func syncRepeatedLogs(with workout: Workout, onto session: inout WorkoutSession) {
        let recommendedByID = Dictionary(
            uniqueKeysWithValues: workout.exercises.map { ($0.id, $0.recommendedSets) }
        )
        for index in session.exerciseLogs.indices {
            let workoutExerciseID = session.exerciseLogs[index].workoutExercise.id
            if let recommended = recommendedByID[workoutExerciseID] {
                session.exerciseLogs[index].workoutExercise.recommendedSets = recommended
            }
            trimWorkingPrefills(
                &session.exerciseLogs[index],
                to: session.exerciseLogs[index].workoutExercise.recommendedSets
            )
        }
    }

    private static func trimWorkingPrefills(_ log: inout ExerciseLog, to recommendedSets: Int) {
        guard log.workoutExercise.cardioPrescription == nil else { return }
        let target = max(1, recommendedSets)
        var keptWorking = 0
        log.prefilledSets = log.prefilledSets.filter { set in
            if set.setType == .warmup || set.cardioMetrics != nil {
                return true
            }
            if keptWorking < target {
                keptWorking += 1
                return true
            }
            return false
        }
    }

    static func originalSetsMatch(_ lhs: DynamicProgram, _ rhs: DynamicProgram) -> Bool {
        lhs.blocks.map { block in
            block.weeklyTemplates.map { template in
                template.slots.map(\.sets)
            }
        } == rhs.blocks.map { block in
            block.weeklyTemplates.map { template in
                template.slots.map(\.sets)
            }
        }
    }

    private static func trimmedBlock(
        _ block: ProgramBlock,
        envelope: RampInEnvelopeV1
    ) -> ProgramBlock {
        var copy = block
        copy.weeklyTemplates = block.weeklyTemplates.map { template in
            var next = template
            next.slots = template.slots.map { slot in
                trimmedSlot(slot, envelope: envelope)
            }
            return next
        }
        if var warmUp = block.warmUpTemplate {
            warmUp = warmUp.map { trimmedSlot($0, envelope: envelope, allowWarmUp: true) }
            copy.warmUpTemplate = warmUp
        }
        return copy
    }

    private static func trimmedSlot(
        _ slot: SplitBuilderEditableSlot,
        envelope: RampInEnvelopeV1,
        allowWarmUp: Bool = false
    ) -> SplitBuilderEditableSlot {
        if slot.modality == .cardio { return slot }
        if slot.isWarmUp && !allowWarmUp { return slot }
        var copy = slot
        copy.sets = RampInCueMath.trimmedWorkingSets(
            programmedSets: max(1, slot.sets),
            completedSessions: envelope.completedSessions,
            plannedSessions: envelope.sessionCount.rawValue
        )
        return copy
    }
}

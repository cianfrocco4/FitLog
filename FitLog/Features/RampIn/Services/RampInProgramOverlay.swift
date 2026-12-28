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

    static func apply(
        to workout: inout Workout,
        envelope: RampInEnvelopeV1,
        library: [Exercise] = []
    ) {
        guard envelope.isActive else { return }
        for index in workout.exercises.indices {
            if isCardioRow(workout.exercises[index], library: library) { continue }
            let programmed = max(1, workout.exercises[index].recommendedSets)
            workout.exercises[index].recommendedSets = RampInCueMath.trimmedWorkingSets(
                programmedSets: programmed,
                completedSessions: envelope.completedSessions,
                plannedSessions: envelope.sessionCount.rawValue
            )
        }
    }

    /// Direct row prescription, flexible-slot blueprint prescription, or library cardio modality.
    static func isCardioRow(_ workoutExercise: WorkoutExercise, library: [Exercise]) -> Bool {
        CardioWorkoutExerciseHelpers.isCardioLoggingRow(workoutExercise, exercises: library)
    }

    /// Applies the same session overlay used by `startWorkout` to a repeated session.
    /// Restores library programmed volume first so an already-ramped snapshot is not trimmed twice.
    /// When Ramp-in is no longer active, programmed volume is restored and prefills stay as copied.
    static func applyRepeatSessionOverlay(
        to session: inout WorkoutSession,
        programmedWorkout: Workout? = nil,
        envelope: RampInEnvelopeV1,
        library: [Exercise] = []
    ) {
        restoreProgrammedRecommendedSets(
            from: programmedWorkout,
            onto: &session,
            library: library
        )
        if envelope.isActive {
            // Without a library match, the snapshot may already be ramped. Trimming again
            // would compound the reduction, so only re-apply when programmed volume is known.
            if programmedWorkout != nil {
                apply(to: &session.workout, envelope: envelope, library: library)
            }
            syncRepeatedLogs(with: session.workout, onto: &session, library: library)
        } else if programmedWorkout != nil {
            syncRecommendedSetsOntoLogs(with: session.workout, onto: &session)
        }
    }

    private static func restoreProgrammedRecommendedSets(
        from programmedWorkout: Workout?,
        onto session: inout WorkoutSession,
        library: [Exercise]
    ) {
        guard let programmedWorkout else { return }
        var claimedExerciseIDs = Set<UUID>()
        for index in session.workout.exercises.indices {
            let current = session.workout.exercises[index]
            guard !isCardioRow(current, library: library) else { continue }
            guard let match = matchingProgrammedExercise(
                current,
                at: index,
                sessionWorkout: session.workout,
                programmedWorkout: programmedWorkout,
                claimedIDs: &claimedExerciseIDs
            ) else { continue }
            session.workout.exercises[index].recommendedSets = max(
                current.recommendedSets,
                match.recommendedSets
            )
        }
        claimedExerciseIDs.removeAll()
        for index in session.exerciseLogs.indices {
            let current = session.exerciseLogs[index].workoutExercise
            guard !isCardioRow(current, library: library) else { continue }
            let rowIndex = session.workout.exercises.firstIndex(where: { $0.id == current.id }) ?? index
            guard let match = matchingProgrammedExercise(
                current,
                at: rowIndex,
                sessionWorkout: session.workout,
                programmedWorkout: programmedWorkout,
                claimedIDs: &claimedExerciseIDs
            ) else { continue }
            session.exerciseLogs[index].workoutExercise.recommendedSets = max(
                current.recommendedSets,
                match.recommendedSets
            )
        }
    }

    private static func matchingProgrammedExercise(
        _ exercise: WorkoutExercise,
        at index: Int,
        sessionWorkout: Workout,
        programmedWorkout: Workout,
        claimedIDs: inout Set<UUID>
    ) -> WorkoutExercise? {
        func claim(_ match: WorkoutExercise) -> WorkoutExercise? {
            guard !claimedIDs.contains(match.id) else { return nil }
            claimedIDs.insert(match.id)
            return match
        }

        if let match = programmedWorkout.exercises.first(where: { $0.id == exercise.id }) {
            return claim(match)
        }

        if let sessionSlotID = slotID(for: exercise, in: sessionWorkout),
           let match = programmedWorkout.exercises.first(where: {
               slotID(for: $0, in: programmedWorkout) == sessionSlotID
           }) {
            return claim(match)
        }

        if let exerciseId = exercise.exerciseId {
            let candidates = programmedWorkout.exercises.filter {
                $0.exerciseId == exerciseId && !claimedIDs.contains($0.id)
            }
            if candidates.count == 1, let match = candidates.first {
                return claim(match)
            }
        }

        // Flexible sessions mint new row ids. Match by position only when the workout
        // still has the same number of exercises, so an added finisher cannot shift the row.
        guard sessionWorkout.exercises.count == programmedWorkout.exercises.count,
              programmedWorkout.exercises.indices.contains(index)
        else { return nil }
        return claim(programmedWorkout.exercises[index])
    }

    private static func slotID(for exercise: WorkoutExercise, in workout: Workout) -> UUID? {
        workout.templateSlotId(forWorkoutExerciseRow: exercise.id)
            ?? exercise.originSlotId
            ?? exercise.templateSlotId
    }

    private static func syncRecommendedSetsOntoLogs(with workout: Workout, onto session: inout WorkoutSession) {
        let recommendedByID = Dictionary(
            uniqueKeysWithValues: workout.exercises.map { ($0.id, $0.recommendedSets) }
        )
        for index in session.exerciseLogs.indices {
            let workoutExerciseID = session.exerciseLogs[index].workoutExercise.id
            if let recommended = recommendedByID[workoutExerciseID] {
                session.exerciseLogs[index].workoutExercise.recommendedSets = recommended
            }
        }
    }

    private static func syncRepeatedLogs(
        with workout: Workout,
        onto session: inout WorkoutSession,
        library: [Exercise]
    ) {
        syncRecommendedSetsOntoLogs(with: workout, onto: &session)
        for index in session.exerciseLogs.indices {
            trimWorkingPrefills(
                &session.exerciseLogs[index],
                to: session.exerciseLogs[index].workoutExercise.recommendedSets,
                library: library
            )
        }
    }

    private static func trimWorkingPrefills(
        _ log: inout ExerciseLog,
        to recommendedSets: Int,
        library: [Exercise]
    ) {
        guard !isCardioRow(log.workoutExercise, library: library) else { return }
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

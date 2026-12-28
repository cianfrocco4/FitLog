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

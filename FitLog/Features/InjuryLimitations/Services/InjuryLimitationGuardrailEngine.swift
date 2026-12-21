//
//  InjuryLimitationGuardrailEngine.swift
//  FitLog
//
//  Deterministic mapping from active limitations to contraindicated movements
//  and biomechanically safer library substitutions. Pure Swift; no persistence.
//

import Foundation

enum InjuryLimitationGuardrailDecision: Equatable, Sendable {
    case clear
    case modify(regions: [InjuryLimitationRegion], cue: String)
    case avoid(regions: [InjuryLimitationRegion], cue: String, substitution: Exercise?)
}

struct InjuryLimitationAdvisory: Equatable, Sendable {
    var exerciseName: String
    var decision: InjuryLimitationGuardrailDecision
    var substitutionName: String?
    var isBlocking: Bool
    var exerciseId: UUID? = nil
    var occurrenceIndex: Int = 0
    var showsSwap: Bool = true
    var unavailableSwapMessage: String? = nil

    var isVisible: Bool {
        switch decision {
        case .clear: return false
        case .modify, .avoid: return true
        }
    }
}

enum InjuryLimitationGuardrailEngine {
    static let maxPromptCharacters = 420

    static func trainingLimitations(from limitations: [InjuryLimitation]) -> [TrainingLimitation] {
        limitations.map { $0.asTrainingLimitation() }
    }

    static func activeTrainingLimitations(
        store: any InjuryLimitationStore = UserDefaultsInjuryLimitationStore()
    ) -> [TrainingLimitation] {
        trainingLimitations(from: store.loadActive())
    }

    static func evaluate(
        exercise: Exercise,
        displayName: String? = nil,
        library: [Exercise],
        limitations: [InjuryLimitation]
    ) -> InjuryLimitationGuardrailDecision {
        evaluate(
            exercise: exercise,
            displayName: displayName,
            library: library,
            trainingLimitations: trainingLimitations(from: limitations.filter(\.isActive))
        )
    }

    static func evaluate(
        exercise: Exercise,
        displayName: String? = nil,
        library: [Exercise],
        trainingLimitations: [TrainingLimitation]
    ) -> InjuryLimitationGuardrailDecision {
        let active = trainingLimitations.filter { $0.status == .active }
        guard !active.isEmpty else { return .clear }

        switch LimitationExerciseMatcher.match(
            exercise: exercise,
            displayName: displayName,
            limitations: active
        ) {
        case .none:
            return .clear
        case .modifyCapLoad(let regions):
            return .modify(
                regions: regions.map(InjuryLimitationRegion.init),
                cue: InjuryLimitationCopy.modifyCue
            )
        case .avoid(let regions):
            let swap = suggestedSubstitution(
                for: exercise,
                library: library,
                trainingLimitations: active
            )
            return .avoid(
                regions: regions.map(InjuryLimitationRegion.init),
                cue: InjuryLimitationCopy.avoidCue,
                substitution: swap
            )
        }
    }

    static func suggestedSubstitution(
        for exercise: Exercise,
        library: [Exercise],
        limitations: [InjuryLimitation]
    ) -> Exercise? {
        suggestedSubstitution(
            for: exercise,
            library: library,
            trainingLimitations: trainingLimitations(from: limitations.filter(\.isActive))
        )
    }

    static func suggestedSubstitution(
        for exercise: Exercise,
        library: [Exercise],
        trainingLimitations: [TrainingLimitation]
    ) -> Exercise? {
        let active = trainingLimitations.filter { $0.status == .active }
        let ranked = ExerciseSubstitutionService.candidates(
            for: exercise,
            in: library,
            limit: 8,
            limitations: active
        )
        if let match = ranked.first(where: { candidate in
            candidate.id != exercise.id && !isAvoidMatch(candidate, limitations: active)
        }) {
            return match
        }
        return fallbackSubstitution(for: exercise, library: library, limitations: active)
    }

    private static func fallbackSubstitution(
        for exercise: Exercise,
        library: [Exercise],
        limitations: [TrainingLimitation]
    ) -> Exercise? {
        let sourceMuscles = Set(exercise.targetedMuscles)
        let sourcePattern = LimitationExerciseMatcher.inferredPattern(for: exercise)
        let similar = library.filter { candidate in
            guard candidate.id != exercise.id, candidate.modality == .strength else { return false }
            guard !isAvoidMatch(candidate, limitations: limitations) else { return false }
            let sharedMuscles = !Set(candidate.targetedMuscles).isDisjoint(with: sourceMuscles)
            let samePattern = sourcePattern != nil
                && LimitationExerciseMatcher.inferredPattern(for: candidate) == sourcePattern
            return sharedMuscles || samePattern
        }
        return similar.sorted { lhs, rhs in
            let leftShared = Set(lhs.targetedMuscles).intersection(sourceMuscles).count
            let rightShared = Set(rhs.targetedMuscles).intersection(sourceMuscles).count
            if leftShared != rightShared { return leftShared > rightShared }
            return lhs.name < rhs.name
        }.first
    }

    private static func isAvoidMatch(_ exercise: Exercise, limitations: [TrainingLimitation]) -> Bool {
        if case .avoid = LimitationExerciseMatcher.match(exercise: exercise, limitations: limitations) {
            return true
        }
        return false
    }

    static func advisories(
        exerciseNames: [String],
        library: [Exercise],
        limitations: [InjuryLimitation]
    ) -> [InjuryLimitationAdvisory] {
        let active = limitations.filter(\.isActive)
        guard !active.isEmpty else { return [] }
        return exerciseNames.compactMap { name in
            guard let exercise = resolveExercise(named: name, overrideId: nil, library: library) else {
                return nil
            }
            let decision = evaluate(
                exercise: exercise,
                displayName: name,
                library: library,
                limitations: active
            )
            switch decision {
            case .clear:
                return nil
            case .modify:
                return InjuryLimitationAdvisory(
                    exerciseName: name,
                    decision: decision,
                    substitutionName: nil,
                    isBlocking: false
                )
            case .avoid(_, _, let substitution):
                return InjuryLimitationAdvisory(
                    exerciseName: name,
                    decision: decision,
                    substitutionName: substitution?.name,
                    isBlocking: false
                )
            }
        }
    }

    static func apply(
        to proposal: WorkoutSplitProposal,
        library: [Exercise],
        limitations: [InjuryLimitation]
    ) -> WorkoutSplitProposal {
        apply(
            to: proposal,
            library: library,
            trainingLimitations: trainingLimitations(from: limitations.filter(\.isActive))
        )
    }

    static func apply(
        to proposal: WorkoutSplitProposal,
        library: [Exercise],
        trainingLimitations: [TrainingLimitation]
    ) -> WorkoutSplitProposal {
        let active = trainingLimitations.filter { $0.status == .active }
        guard !active.isEmpty else { return proposal }

        let workouts = proposal.workouts.map { day in
            WorkoutSplitProposalDay(
                name: day.name,
                focus: day.focus,
                exercises: day.exercises.map { item in
                    substitutedExerciseItem(item, library: library, limitations: active)
                },
                slots: day.slots.map { slot in
                    substitutedSlot(slot, library: library, limitations: active)
                }
            )
        }
        return WorkoutSplitProposal(
            rationale: proposal.rationale,
            sessionsPerWeek: proposal.sessionsPerWeek,
            preferredWeekdays: proposal.preferredWeekdays,
            workouts: workouts
        )
    }

    static func apply(
        to program: DynamicProgram,
        library: [Exercise],
        limitations: [InjuryLimitation]
    ) -> DynamicProgram {
        apply(
            to: program,
            library: library,
            trainingLimitations: trainingLimitations(from: limitations.filter(\.isActive))
        )
    }

    static func apply(
        to program: DynamicProgram,
        library: [Exercise],
        trainingLimitations: [TrainingLimitation]
    ) -> DynamicProgram {
        let active = trainingLimitations.filter { $0.status == .active }
        guard !active.isEmpty else { return program }

        var next = program
        next.blocks = program.blocks.map { block in
            var updated = block
            updated.weeklyTemplates = block.weeklyTemplates.map { template in
                var day = template
                day.slots = template.slots.map { slot in
                    substitutedEditableSlot(slot, library: library, limitations: active)
                }
                return day
            }
            return updated
        }
        return next
    }

    static func applyUsingSavedProfile(
        to program: DynamicProgram,
        library: [Exercise],
        store: any InjuryLimitationStore = UserDefaultsInjuryLimitationStore()
    ) -> DynamicProgram {
        apply(to: program, library: library, limitations: store.loadActive())
    }

    static func applyUsingSavedProfile(
        to proposal: WorkoutSplitProposal,
        library: [Exercise],
        store: any InjuryLimitationStore = UserDefaultsInjuryLimitationStore()
    ) -> WorkoutSplitProposal {
        apply(to: proposal, library: library, limitations: store.loadActive())
    }

    /// Concise, active-only prompt fragment for coach / program generation.
    static func promptAddendum(limitations: [InjuryLimitation]) -> String {
        promptAddendum(trainingLimitations: trainingLimitations(from: limitations.filter(\.isActive)))
    }

    static func promptAddendum(trainingLimitations: [TrainingLimitation]) -> String {
        let active = Array(trainingLimitations.filter { $0.status == .active }.prefix(8))
        guard !active.isEmpty else { return "" }

        let lines = active.map { limitation -> String in
            var line = "\(limitation.region.displayTitle): \(InjuryLimitationSeverity(limitation.mode).displayTitle)"
            if let note = LimitationNoteSanitizer.clean(limitation.note) {
                line += " (\(note))"
            }
            return line
        }
        var text = "Active limitations: \(lines.joined(separator: "; ")). Avoid matching high-stress movements; Modify / Lighten means moderate load and controlled ROM."
        if text.count > maxPromptCharacters {
            text = String(text.prefix(maxPromptCharacters))
        }
        return text
    }

    static func summaryChipText(limitations: [InjuryLimitation]) -> String {
        let active = limitations.filter(\.isActive)
        guard !active.isEmpty else { return "" }
        let parts = active.map { "\($0.region.displayTitle) (\($0.severity == .avoid ? "avoid" : "lighten"))" }
        return parts.joined(separator: ", ")
    }

    // MARK: - Substitution helpers

    private static func substitutedExerciseItem(
        _ item: WorkoutSplitProposalExerciseItem,
        library: [Exercise],
        limitations: [TrainingLimitation]
    ) -> WorkoutSplitProposalExerciseItem {
        guard let exercise = resolveExercise(
            named: item.name,
            overrideId: item.libraryExerciseOverrideId,
            library: library
        ) else {
            return item
        }
        guard case .avoid(_, _, let substitution) = evaluate(
            exercise: exercise,
            displayName: item.name,
            library: library,
            trainingLimitations: limitations
        ), let substitution else {
            return item
        }
        return WorkoutSplitProposalExerciseItem(
            name: substitution.name,
            sets: item.sets,
            reps: item.reps,
            libraryExerciseOverrideId: substitution.id
        )
    }

    private static func substitutedSlot(
        _ slot: WorkoutSplitProposalSlotItem,
        library: [Exercise],
        limitations: [TrainingLimitation]
    ) -> WorkoutSplitProposalSlotItem {
        guard let name = slot.suggestedExerciseName?.trimmingCharacters(in: .whitespacesAndNewlines),
              !name.isEmpty,
              let exercise = resolveExercise(
                named: name,
                overrideId: slot.suggestedExerciseOverrideId,
                library: library
              ) else {
            return slot
        }
        guard case .avoid(_, _, let substitution) = evaluate(
            exercise: exercise,
            displayName: name,
            library: library,
            trainingLimitations: limitations
        ), let substitution else {
            return slot
        }
        return WorkoutSplitProposalSlotItem(
            label: slot.label,
            targetMuscleNames: slot.targetMuscleNames,
            sets: slot.sets,
            reps: slot.reps,
            suggestedExerciseName: substitution.name,
            suggestedExerciseOverrideId: substitution.id
        )
    }

    private static func substitutedEditableSlot(
        _ slot: SplitBuilderEditableSlot,
        library: [Exercise],
        limitations: [TrainingLimitation]
    ) -> SplitBuilderEditableSlot {
        guard slot.modality != .cardio else { return slot }
        guard let name = slot.suggestedExerciseName?.trimmingCharacters(in: .whitespacesAndNewlines),
              !name.isEmpty,
              let exercise = resolveExercise(
                named: name,
                overrideId: slot.suggestedExerciseOverrideId,
                library: library
              ) else {
            return slot
        }
        guard case .avoid(_, _, let substitution) = evaluate(
            exercise: exercise,
            displayName: name,
            library: library,
            trainingLimitations: limitations
        ), let substitution else {
            return slot
        }
        var next = slot
        next.suggestedExerciseName = substitution.name
        next.suggestedExerciseOverrideId = substitution.id
        return next
    }

    static func resolveExercise(
        named name: String,
        overrideId: UUID?,
        library: [Exercise]
    ) -> Exercise? {
        if let overrideId, let match = library.first(where: { $0.id == overrideId }) {
            return match
        }
        let needle = LimitationExerciseMatcher.normalize(name)
        guard !needle.isEmpty else { return nil }
        return library.first { LimitationExerciseMatcher.normalize($0.name) == needle }
    }
}

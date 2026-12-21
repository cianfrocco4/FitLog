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

    /// Compact InjuryLimitation fixtures only. Saved profiles must use full TrainingLimitation records.
    static func trainingLimitations(from limitations: [InjuryLimitation]) -> [TrainingLimitation] {
        limitations.map { $0.asTrainingLimitation() }
    }

    static func activeTrainingLimitations(
        store: any LimitationStoring = UserDefaultsLimitationStore()
    ) -> [TrainingLimitation] {
        LimitationActiveLookup.active(from: store)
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
        advisories(
            exerciseNames: exerciseNames,
            library: library,
            trainingLimitations: trainingLimitations(from: limitations.filter(\.isActive))
        )
    }

    static func advisories(
        exerciseNames: [String],
        library: [Exercise],
        trainingLimitations: [TrainingLimitation]
    ) -> [InjuryLimitationAdvisory] {
        let active = trainingLimitations.filter { $0.status == .active }
        guard !active.isEmpty else { return [] }
        return exerciseNames.compactMap { name in
            guard let exercise = resolveExercise(named: name, overrideId: nil, library: library) else {
                return nil
            }
            let decision = evaluate(
                exercise: exercise,
                displayName: name,
                library: library,
                trainingLimitations: active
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

        var removalNotes: [String] = []
        let workouts = proposal.workouts.map { day in
            WorkoutSplitProposalDay(
                name: day.name,
                focus: day.focus,
                exercises: day.exercises.compactMap { item in
                    guardedExerciseItem(item, library: library, limitations: active, removalNotes: &removalNotes)
                },
                slots: day.slots.compactMap { slot in
                    guardedSlot(slot, library: library, limitations: active, removalNotes: &removalNotes)
                }
            )
        }
        let rationale = removalNotes.isEmpty
            ? proposal.rationale
            : ([proposal.rationale] + removalNotes).joined(separator: " ")
        return WorkoutSplitProposal(
            rationale: rationale,
            sessionsPerWeek: proposal.sessionsPerWeek,
            preferredWeekdays: proposal.preferredWeekdays,
            workouts: workouts
        )
    }

    static func apply(
        to program: DynamicProgram,
        library: [Exercise],
        limitations: [InjuryLimitation],
        sessionDurationMinutes: Int? = nil
    ) -> DynamicProgram {
        apply(
            to: program,
            library: library,
            trainingLimitations: trainingLimitations(from: limitations.filter(\.isActive)),
            sessionDurationMinutes: sessionDurationMinutes
        )
    }

    static func apply(
        to program: DynamicProgram,
        library: [Exercise],
        trainingLimitations: [TrainingLimitation],
        sessionDurationMinutes: Int? = nil
    ) -> DynamicProgram {
        let active = trainingLimitations.filter { $0.status == .active }
        guard !active.isEmpty else { return program }

        var next = program
        next.blocks = program.blocks.map { block in
            var updated = block
            updated.weeklyTemplates = block.weeklyTemplates.map { template in
                var day = template
                var removalNotes: [String] = []
                day.slots = template.slots.compactMap { slot in
                    guardedEditableSlot(slot, library: library, limitations: active, removalNotes: &removalNotes)
                }
                if !removalNotes.isEmpty {
                    day.dayNotes = appendedNotes(day.dayNotes, removalNotes)
                    day = refillThinDay(
                        day,
                        library: library,
                        limitations: active,
                        sessionDurationMinutes: sessionDurationMinutes
                    )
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
        store: any LimitationStoring = UserDefaultsLimitationStore(),
        sessionDurationMinutes: Int? = nil
    ) -> DynamicProgram {
        apply(
            to: program,
            library: library,
            trainingLimitations: activeTrainingLimitations(store: store),
            sessionDurationMinutes: sessionDurationMinutes
        )
    }

    static func applyUsingSavedProfile(
        to proposal: WorkoutSplitProposal,
        library: [Exercise],
        store: any LimitationStoring = UserDefaultsLimitationStore()
    ) -> WorkoutSplitProposal {
        apply(to: proposal, library: library, trainingLimitations: activeTrainingLimitations(store: store))
    }

    static func removalWarnings(from program: DynamicProgram) -> [String] {
        program.blocks
            .flatMap(\.weeklyTemplates)
            .flatMap { template in
                (template.dayNotes ?? "")
                    .split(separator: "\n")
                    .map(String.init)
                    .filter { $0.contains(InjuryLimitationCopy.removedAvoidPrefix) }
            }
            .reduce(into: [String]()) { unique, warning in
                if !unique.contains(warning) {
                    unique.append(warning)
                }
            }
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
        summaryChipText(trainingLimitations: trainingLimitations(from: limitations.filter(\.isActive)))
    }

    static func summaryChipText(trainingLimitations: [TrainingLimitation]) -> String {
        let active = trainingLimitations.filter { $0.status == .active }
        guard !active.isEmpty else { return "" }
        let parts = active.map { limitation in
            let mode = limitation.mode == .avoid ? "avoid" : "lighten"
            return "\(limitation.region.displayTitle) (\(mode))"
        }
        return parts.joined(separator: ", ")
    }

    // MARK: - Substitution helpers

    private static func guardedExerciseItem(
        _ item: WorkoutSplitProposalExerciseItem,
        library: [Exercise],
        limitations: [TrainingLimitation],
        removalNotes: inout [String]
    ) -> WorkoutSplitProposalExerciseItem? {
        guard let exercise = resolveExercise(
            named: item.name,
            overrideId: item.libraryExerciseOverrideId,
            library: library
        ) else {
            return item
        }
        switch evaluate(
            exercise: exercise,
            displayName: item.name,
            library: library,
            trainingLimitations: limitations
        ) {
        case .avoid(_, _, let substitution):
            guard let substitution else {
                removalNotes.append(InjuryLimitationCopy.removedAvoidNote(exerciseName: item.name))
                return nil
            }
            return WorkoutSplitProposalExerciseItem(
                name: substitution.name,
                sets: item.sets,
                reps: item.reps,
                libraryExerciseOverrideId: substitution.id
            )
        case .clear, .modify:
            return item
        }
    }

    private static func guardedSlot(
        _ slot: WorkoutSplitProposalSlotItem,
        library: [Exercise],
        limitations: [TrainingLimitation],
        removalNotes: inout [String]
    ) -> WorkoutSplitProposalSlotItem? {
        guard let name = slot.suggestedExerciseName?.trimmingCharacters(in: .whitespacesAndNewlines),
              !name.isEmpty,
              let exercise = resolveExercise(
                named: name,
                overrideId: slot.suggestedExerciseOverrideId,
                library: library
              ) else {
            return slot
        }
        switch evaluate(
            exercise: exercise,
            displayName: name,
            library: library,
            trainingLimitations: limitations
        ) {
        case .avoid(_, _, let substitution):
            guard let substitution else {
                removalNotes.append(InjuryLimitationCopy.removedAvoidNote(exerciseName: name))
                return nil
            }
            return WorkoutSplitProposalSlotItem(
                label: slot.label,
                targetMuscleNames: slot.targetMuscleNames,
                sets: slot.sets,
                reps: slot.reps,
                suggestedExerciseName: substitution.name,
                suggestedExerciseOverrideId: substitution.id
            )
        case .clear, .modify:
            return slot
        }
    }

    private static func guardedEditableSlot(
        _ slot: SplitBuilderEditableSlot,
        library: [Exercise],
        limitations: [TrainingLimitation],
        removalNotes: inout [String]
    ) -> SplitBuilderEditableSlot? {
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
        switch evaluate(
            exercise: exercise,
            displayName: name,
            library: library,
            trainingLimitations: limitations
        ) {
        case .avoid(_, _, let substitution):
            guard let substitution else {
                removalNotes.append(InjuryLimitationCopy.removedAvoidNote(exerciseName: name))
                return nil
            }
            var next = slot
            next.suggestedExerciseName = substitution.name
            next.suggestedExerciseOverrideId = substitution.id
            return next
        case .clear, .modify:
            return slot
        }
    }

    private static func appendedNotes(_ existing: String?, _ notes: [String]) -> String {
        let prefix = existing?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let existingLines = Set(
            prefix.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        )
        let addition = notes.filter { !existingLines.contains($0) }.joined(separator: "\n")
        if addition.isEmpty { return prefix }
        if prefix.isEmpty { return addition }
        return prefix + "\n" + addition
    }

    /// Restores a day to 3 strength slots using only exercises that do not match Avoid.
    /// A leftover cardio finisher does not skip refill; conditioning-only days never reach this path.
    private static func refillThinDay(
        _ day: BlockWeeklyTemplate,
        library: [Exercise],
        limitations: [TrainingLimitation],
        sessionDurationMinutes: Int?
    ) -> BlockWeeklyTemplate {
        var next = day
        let limits = SessionBudget.limits(forSessionMinutes: sessionDurationMinutes)
        let strengthSlots = { next.slots.filter { $0.modality != .cardio } }
        let strengthCount = { strengthSlots().count }
        let strengthSets = { strengthSlots().reduce(0) { $0 + max(0, $1.sets) } }
        guard strengthCount() < 3 else { return next }

        var used = Set(
            next.slots.compactMap { $0.suggestedExerciseName?.lowercased() }
                + next.slots.map { $0.label.lowercased() }
        )
        let remainingMuscles = Set(next.slots.flatMap(\.targetMuscleNames).map { $0.lowercased() })
        let dayHaystack = (next.dayName + " " + next.focus).lowercased()
        let safe = library
            .filter { $0.modality == .strength || $0.modality == .hybrid }
            .filter { !isAvoidMatch($0, limitations: limitations) }
            .sorted { lhs, rhs in
                let leftScore = refillScore(
                    lhs,
                    remainingMuscles: remainingMuscles,
                    dayHaystack: dayHaystack
                )
                let rightScore = refillScore(
                    rhs,
                    remainingMuscles: remainingMuscles,
                    dayHaystack: dayHaystack
                )
                if leftScore != rightScore { return leftScore > rightScore }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }

        while strengthCount() < 3, strengthCount() < limits.maxStrengthSlots {
            while strengthSets() >= limits.maxStrengthWorkingSets {
                guard freeWorkingSetBudget(&next) else { break }
            }
            let remainingBudget = limits.maxStrengthWorkingSets - strengthSets()
            guard remainingBudget >= 1 else { break }
            guard let exercise = safe.first(where: { !used.contains($0.name.lowercased()) }) else { break }
            used.insert(exercise.name.lowercased())
            let slot = SplitBuilderEditableSlot(
                label: exercise.name,
                targetMuscleNames: exercise.targetedMuscles.map(\.rawValue),
                sets: min(3, remainingBudget),
                reps: "8-12",
                suggestedExerciseName: exercise.name,
                suggestedExerciseOverrideId: exercise.id
            )
            if let finisherIndex = next.slots.lastIndex(where: { $0.modality == .cardio }) {
                next.slots.insert(slot, at: finisherIndex)
            } else {
                next.slots.append(slot)
            }
        }
        return next
    }

    /// Drops one working set from the last strength slot that still has more than 1 set.
    private static func freeWorkingSetBudget(_ day: inout BlockWeeklyTemplate) -> Bool {
        for index in day.slots.indices.reversed() {
            let slot = day.slots[index]
            guard slot.modality != .cardio, slot.sets > 1 else { continue }
            day.slots[index] = slot.updatingSets(slot.sets - 1)
            return true
        }
        return false
    }

    private static func refillScore(
        _ exercise: Exercise,
        remainingMuscles: Set<String>,
        dayHaystack: String
    ) -> Int {
        let muscles = Set(exercise.targetedMuscles.map { $0.rawValue.lowercased() })
        let shared = muscles.intersection(remainingMuscles).count
        let dayMatch = muscles.contains { dayHaystack.contains($0) } ? 1 : 0
        return shared * 10 + dayMatch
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

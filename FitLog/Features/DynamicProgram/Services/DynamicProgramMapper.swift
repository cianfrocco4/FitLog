//
//  DynamicProgramMapper.swift
//  FitLog
//
//  Maps `WorkoutSplitProposal` into `DynamicProgram` / `ProgramBlock` / `BlockWeeklyTemplate`.
//

import Foundation

enum DynamicProgramMapper {
    /// Resolves cardio settings for a block spec, merging global wizard input with per-block overrides.
    static func resolvedCardioConfiguration(
        for spec: DynamicBlockGenerationSpec,
        request: DynamicProgramGenerationRequest,
        defaultPreference: CardioProgramPreference? = nil
    ) -> CardioProgramConfiguration {
        var config = CardioProgramConfiguration.fromSplitInput(request.splitInput)
        if let defaultPreference, config.preference == .none {
            config.preference = defaultPreference
        }
        if let goal = spec.cardioGoal { config.goal = goal }
        if let pref = spec.cardioPreference { config.preference = pref }
        if let count = spec.cardioDedicatedDayCount { config.dedicatedDayCount = count }
        if let minutes = spec.cardioFinisherDurationMinutes {
            config.finisherDurationMinutes = CardioProgramConfiguration.clampedFinisherMinutes(minutes)
        }
        if let zone = spec.cardioFinisherZone { config.finisherZone = zone }
        if let progression = spec.cardioWeeklyProgressionMinutes {
            config.weeklyProgressionMinutes = progression
        }
        switch spec.focus.kind {
        case .endurance:
            config.preference = .dedicatedDays
            config.goal = .enduranceBuilding
        case .hybrid:
            config.preference = .mixed
        default:
            break
        }
        return config
    }

    /// Converts each rotation day in the proposal to a weekly template.
    static func weeklyTemplates(
        from proposal: WorkoutSplitProposal,
        blockFocus: BlockFocus? = nil,
        library: [Exercise] = [],
        configuration: CardioProgramConfiguration = .none
    ) -> [BlockWeeklyTemplate] {
        if blockFocus?.kind == .endurance {
            return CardioProgramTemplates.enduranceWeeklyTemplates(
                sessionsPerWeek: proposal.sessionsPerWeek,
                library: library,
                configuration: configuration
            )
        }
        let base = proposal.workouts.map { day in
            let editable = SplitBuilderEditableDay(from: day, library: library)
            return BlockWeeklyTemplate(
                dayName: editable.name,
                focus: editable.focus,
                slots: editable.slots,
                dayNotes: editable.dayNotes
            )
        }
        var config = configuration
        if blockFocus?.kind == .hybrid { config.preference = .mixed }
        return applyCardioPreference(
            to: base,
            preference: config.preference,
            sessionsPerWeek: proposal.sessionsPerWeek,
            library: library,
            configuration: config
        )
    }

    /// Injects cardio slots or days based on the user's program-builder cardio preference.
    static func applyCardioPreference(
        to templates: [BlockWeeklyTemplate],
        preference: CardioProgramPreference,
        sessionsPerWeek: Int,
        library: [Exercise],
        configuration: CardioProgramConfiguration = .none
    ) -> [BlockWeeklyTemplate] {
        guard preference != .none, !templates.isEmpty else { return templates }

        var result = templates
        var config = configuration
        config.preference = preference

        if preference.includesPostWorkoutFinishers {
            result = result.map { day in
                var copy = day
                let hasCardio = copy.slots.contains { $0.modality == .cardio }
                if !hasCardio {
                    copy.slots.append(CardioProgramTemplates.finisherSlot(library: library, configuration: config))
                }
                return copy
            }
        }

        if preference.includesDedicatedCardioDays {
            let cardioDayCount = min(max(1, config.dedicatedDayCount), 4)
            let dedicatedDays = (0 ..< cardioDayCount).map { index in
                CardioProgramTemplates.dedicatedCardioDay(library: library, index: index, configuration: config)
            }
            // Keep rolling strength rotations intact. Guided Coach already requests
            // `sessionsPerWeek - dedicatedDayCount` strength templates before this append.
            if result.count + dedicatedDays.count <= 7 {
                result.append(contentsOf: dedicatedDays)
            } else {
                // Cap at 7 templates by dropping only the overflow, and keep at least one strength day.
                let overflow = result.count + dedicatedDays.count - 7
                let minStrength = result.isEmpty ? 0 : 1
                let keepCount = max(minStrength, result.count - overflow)
                var updated = Array(result.prefix(keepCount))
                let remainingSlots = max(0, 7 - updated.count)
                updated.append(contentsOf: dedicatedDays.prefix(remainingSlots))
                result = updated
            }
        }

        return result
    }

    /// Fresh copies with new template and slot ids (for additional blocks).
    static func duplicateWeeklyTemplates(_ templates: [BlockWeeklyTemplate]) -> [BlockWeeklyTemplate] {
        templates.map { t in
            let oldIds = t.slots.map(\.id)
            let freshSlots = t.slots.map { $0.withNewSlotId() }
            let idMap = Dictionary(uniqueKeysWithValues: zip(oldIds, freshSlots.map(\.id)))
            let remappedSlots = freshSlots.map { slot in
                slot.remappingGroupingPartnerIds(using: idMap)
            }
            return BlockWeeklyTemplate(
                id: UUID(),
                dayName: t.dayName,
                focus: t.focus,
                slots: remappedSlots,
                dayNotes: t.dayNotes
            )
        }
    }

    static func singleBlock(
        from proposal: WorkoutSplitProposal,
        request: DynamicProgramGenerationRequest,
        library: [Exercise] = []
    ) -> DynamicProgram {
        let spec = request.blockSpecs.first ?? DynamicBlockGenerationSpec(title: "Block 1", focus: BlockFocus(kind: .general, emphasisLabel: ""))
        let blockCardio = resolvedCardioConfiguration(for: spec, request: request)
        let templates = weeklyTemplates(
            from: proposal,
            blockFocus: spec.focus,
            library: library,
            configuration: blockCardio
        )
        let block = ProgramBlock(
            name: spec.title.isEmpty ? "Block 1" : spec.title,
            focus: spec.focus,
            durationWeeks: spec.durationWeeks,
            weeklyTemplates: templates,
            progressionStrategy: spec.progressionStrategy,
            isDeloadBlock: spec.isDeloadBlock,
            volumeMultiplier: spec.volumeMultiplier,
            cardioGoal: blockCardio.goal,
            cardioPreference: blockCardio.preference,
            cardioDedicatedDayCount: blockCardio.dedicatedDayCount,
            cardioFinisherDurationMinutes: blockCardio.finisherDurationMinutes,
            cardioFinisherZone: blockCardio.finisherZone,
            cardioWeeklyProgressionMinutes: blockCardio.weeklyProgressionMinutes
        )
        let name = request.programName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "My program" : request.programName
        let program = DynamicProgram(
            name: name,
            blocks: [block],
            defaultSessionsPerWeek: proposal.sessionsPerWeek,
            preferredWeekdays: proposal.preferredWeekdays,
            busyDayPolicy: request.busyDayPolicy
        )
        return GeneratedProgramNormalizer.normalize(
            program: program,
            input: .init(
                sessionDurationMinutes: request.splitInput.sessionDurationMinutes,
                library: library,
                primaryGoal: request.splitInput.primaryGoal,
                experienceLevel: request.splitInput.experienceLevel
            )
        ).program
    }

    /// Reuses the same rotation templates for each block (focus / duration / progression differ per spec).
    static func multiBlock(
        from proposal: WorkoutSplitProposal,
        request: DynamicProgramGenerationRequest,
        library: [Exercise] = []
    ) -> DynamicProgram {
        let cardioPref = CardioProgramPreference.fromStored(request.splitInput.cardioPreference)
        let rawBaseTemplates = weeklyTemplates(
            from: proposal,
            library: library,
            configuration: .none
        )
        let specs = request.blockSpecs
        let effectiveSpecs: [DynamicBlockGenerationSpec] = {
            if specs.isEmpty {
                return [DynamicBlockGenerationSpec(title: "Block 1", focus: BlockFocus(kind: .general, emphasisLabel: ""))]
            }
            return specs
        }()
        let isMultiBlock = effectiveSpecs.count > 1
        let blocks: [ProgramBlock] = effectiveSpecs.map { spec in
            let blockName = spec.title.isEmpty ? spec.focus.displayTitle : spec.title
            let blockCardio = resolvedCardioConfiguration(for: spec, request: request, defaultPreference: cardioPref)
            let templates: [BlockWeeklyTemplate] = switch spec.focus.kind {
            case .endurance:
                CardioProgramTemplates.enduranceWeeklyTemplates(
                    sessionsPerWeek: proposal.sessionsPerWeek,
                    library: library,
                    configuration: blockCardio
                )
            case .hybrid:
                applyCardioPreference(
                    to: duplicateWeeklyTemplates(rawBaseTemplates),
                    preference: .mixed,
                    sessionsPerWeek: proposal.sessionsPerWeek,
                    library: library,
                    configuration: blockCardio
                )
            default:
                applyCardioPreference(
                    to: duplicateWeeklyTemplates(rawBaseTemplates),
                    preference: blockCardio.preference,
                    sessionsPerWeek: proposal.sessionsPerWeek,
                    library: library,
                    configuration: blockCardio
                )
            }
            let prefixedTemplates = ProgramBlockNaming.applyBlockPrefixIfNeeded(
                to: templates,
                blockName: blockName,
                isMultiBlock: isMultiBlock
            )
            return ProgramBlock(
                name: blockName,
                focus: spec.focus,
                durationWeeks: spec.durationWeeks,
                weeklyTemplates: prefixedTemplates,
                progressionStrategy: spec.progressionStrategy,
                isDeloadBlock: spec.isDeloadBlock,
                volumeMultiplier: spec.volumeMultiplier,
                cardioGoal: blockCardio.goal,
                cardioPreference: blockCardio.preference,
                cardioDedicatedDayCount: blockCardio.dedicatedDayCount,
                cardioFinisherDurationMinutes: blockCardio.finisherDurationMinutes,
                cardioFinisherZone: blockCardio.finisherZone,
                cardioWeeklyProgressionMinutes: blockCardio.weeklyProgressionMinutes
            )
        }
        let name = request.programName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "My program" : request.programName
        let program = DynamicProgram(
            name: name,
            blocks: blocks,
            defaultSessionsPerWeek: proposal.sessionsPerWeek,
            preferredWeekdays: proposal.preferredWeekdays,
            busyDayPolicy: request.busyDayPolicy
        )
        return GeneratedProgramNormalizer.normalize(
            program: program,
            input: .init(
                sessionDurationMinutes: request.splitInput.sessionDurationMinutes,
                library: library,
                primaryGoal: request.splitInput.primaryGoal,
                experienceLevel: request.splitInput.experienceLevel
            )
        ).program
    }

    // MARK: - Local preset fallback (no AI)

    /// Builds a split proposal from library-backed presets when the AI client is not configured.
    static func localWorkoutSplitProposal(
        from structured: WorkoutSplitBuilderStructuredInput,
        library: [Exercise]
    ) -> WorkoutSplitProposal {
        let programming = CoachGoalProgramming.resolve(
            from: structured.primaryGoal,
            experienceLevel: structured.experienceLevel
        )
        let preset = manualPreset(fromSplitPreference: structured.splitPreference, programming: programming)
        let variationMode = SplitBuilderVariationMode(rawValue: structured.variationMode) ?? .balanced
        let days = SplitBuilderSharedFactory.presetDays(
            preset: preset,
            count: structured.sessionsPerWeek,
            variationMode: variationMode,
            customRotationLength: structured.desiredWorkoutRotationLength,
            library: library
        )
        var workouts = days.map { $0.toProposalDay() }
        workouts = applyGoalBiasToLocalWorkouts(workouts, programming: programming, structured: structured)
        let sessions = min(max(1, structured.sessionsPerWeek), 7)
        let preferred = structured.preferredWeekdays.filter { $0 >= 1 && $0 <= 7 }.sorted()
        return WorkoutSplitProposal(
            rationale: "Built from \(AppBrand.name)’s built-in rotation presets for \(programming.goal.rawValue.lowercased()) (no AI). You can edit templates after saving.",
            sessionsPerWeek: sessions,
            preferredWeekdays: preferred,
            workouts: workouts
        )
    }

    private static func manualPreset(
        fromSplitPreference text: String,
        programming: CoachGoalProgramming
    ) -> SplitBuilderManualPreset {
        let t = text.lowercased()
        if t.contains("push") && t.contains("pull") { return .pushPullLegs }
        if t.contains("upper") && t.contains("lower") { return .upperLower }
        if t.contains("full") { return .fullBody }
        if t.contains("bro") || t.contains("muscle group") { return .broSplit }
        // Goal-biased fallback when split preference is vague.
        switch programming.goal {
        case .buildMuscle: return .broSplit
        case .strength, .fatLoss, .performance: return .upperLower
        case .general: return .pushPullLegs
        }
    }

    /// Bias offline presets with goal-appropriate rep labels and optional cardio finishers.
    private static func applyGoalBiasToLocalWorkouts(
        _ workouts: [WorkoutSplitProposalDay],
        programming: CoachGoalProgramming,
        structured: WorkoutSplitBuilderStructuredInput
    ) -> [WorkoutSplitProposalDay] {
        let defaultReps: String
        switch programming.goal {
        case .buildMuscle: defaultReps = "8-12"
        case .strength: defaultReps = "3-6"
        case .fatLoss: defaultReps = "10-15"
        case .performance: defaultReps = "4-8"
        case .general: defaultReps = "6-12"
        }

        let wantsFinisher: Bool = {
            let pref = CardioProgramPreference.fromStored(structured.cardioPreference)
            return pref.includesPostWorkoutFinishers || programming.goal == .fatLoss || programming.goal == .general
        }()

        return workouts.map { day in
            var slots: [WorkoutSplitProposalSlotItem] = day.slots.map { slot in
                let reps = slot.reps.trimmingCharacters(in: .whitespacesAndNewlines)
                let nextReps = (reps.isEmpty || reps == "8-12" || reps == "8–12") ? defaultReps : slot.reps
                return WorkoutSplitProposalSlotItem(
                    label: slot.label,
                    targetMuscleNames: slot.targetMuscleNames,
                    sets: slot.sets,
                    reps: nextReps,
                    suggestedExerciseName: slot.suggestedExerciseName,
                    suggestedExerciseOverrideId: slot.suggestedExerciseOverrideId
                )
            }
            let focus = day.focus ?? ""
            let isCardioDay = focus.lowercased().contains("cardio")
                || day.name.lowercased().contains("cardio")
            if wantsFinisher, !isCardioDay, slots.count < 12 {
                let minutes = structured.cardioFinisherDurationMinutes ?? 10
                slots.append(
                    WorkoutSplitProposalSlotItem(
                        label: "\(minutes)-min Zone 2 finisher",
                        targetMuscleNames: ["Other"],
                        sets: 1,
                        reps: "steady",
                        suggestedExerciseName: nil
                    )
                )
            }
            return WorkoutSplitProposalDay(
                name: day.name,
                focus: day.focus,
                exercises: day.exercises,
                slots: slots
            )
        }
    }

    /// Blank rotation templates for manual program building (no AI, no preset exercises).
    static func blankProgram(from request: DynamicProgramGenerationRequest) -> DynamicProgram {
        let sessions = min(max(1, request.splitInput.sessionsPerWeek), 7)
        let variationMode = SplitBuilderVariationMode(rawValue: request.splitInput.variationMode) ?? .balanced
        let rotationCount = variationMode.targetRotationLength(
            sessionsPerWeek: sessions,
            splitPreferenceText: request.splitInput.splitPreference,
            customCount: request.splitInput.desiredWorkoutRotationLength
        )
        let blankTemplates: [BlockWeeklyTemplate] = (0 ..< rotationCount).map { i in
            BlockWeeklyTemplate(dayName: "Day \(i + 1)", focus: "", slots: [])
        }
        let specs = request.blockSpecs.isEmpty
            ? [DynamicBlockGenerationSpec(title: "Block 1", focus: BlockFocus(kind: .general, emphasisLabel: ""))]
            : request.blockSpecs
        let blocks: [ProgramBlock] = specs.map { spec in
            ProgramBlock(
                name: spec.title.isEmpty ? spec.focus.displayTitle : spec.title,
                focus: spec.focus,
                durationWeeks: spec.durationWeeks,
                weeklyTemplates: duplicateWeeklyTemplates(blankTemplates),
                progressionStrategy: spec.progressionStrategy,
                isDeloadBlock: spec.isDeloadBlock,
                volumeMultiplier: spec.volumeMultiplier
            )
        }
        let name = request.programName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "My program" : request.programName
        let preferred = request.splitInput.preferredWeekdays.filter { $0 >= 1 && $0 <= 7 }.sorted()
        return DynamicProgram(
            name: name,
            blocks: blocks,
            defaultSessionsPerWeek: sessions,
            preferredWeekdays: preferred,
            busyDayPolicy: request.busyDayPolicy,
            generatedWithAI: false
        )
    }
}

// MARK: - Fresh-plan normalizer

/// Deterministic post-generation pass so Review Program checks do not contradict the generator.
enum GeneratedProgramNormalizer {
    struct Input: Equatable {
        var sessionDurationMinutes: Int?
        var library: [Exercise]
        var primaryGoal: String?
        var experienceLevel: String?

        init(
            sessionDurationMinutes: Int? = nil,
            library: [Exercise] = [],
            primaryGoal: String? = nil,
            experienceLevel: String? = nil
        ) {
            self.sessionDurationMinutes = sessionDurationMinutes
            self.library = library
            self.primaryGoal = primaryGoal
            self.experienceLevel = experienceLevel
        }
    }

    struct Note: Equatable, Sendable {
        var message: String
    }

    static func analyzerDays(from templates: [BlockWeeklyTemplate]) -> [SplitProposalProgramAnalyzer.DayInput] {
        templates.map { template in
            SplitProposalProgramAnalyzer.DayInput(
                name: template.dayName,
                focus: template.focus,
                slots: template.slots.map {
                    SplitProposalProgramAnalyzer.SlotInput(
                        label: $0.label,
                        targetMuscleNames: $0.targetMuscleNames,
                        sets: $0.sets,
                        isCardio: $0.modality == .cardio
                    )
                }
            )
        }
    }

    static func analyzerDays(from days: [SplitBuilderEditableDay]) -> [SplitProposalProgramAnalyzer.DayInput] {
        days.map { day in
            SplitProposalProgramAnalyzer.DayInput(
                name: day.name,
                focus: day.focus,
                slots: day.slots.map {
                    SplitProposalProgramAnalyzer.SlotInput(
                        label: $0.label,
                        targetMuscleNames: $0.targetMuscleNames,
                        sets: $0.sets,
                        isCardio: $0.modality == .cardio
                    )
                }
            )
        }
    }

    static func crowdedOrThinWarnings(
        days: [SplitProposalProgramAnalyzer.DayInput],
        sessionDurationMinutes: Int?
    ) -> [SplitProposalProgramWarning] {
        let stats = SplitProposalProgramAnalyzer.stats(for: days)
        return SplitProposalProgramAnalyzer.warnings(
            stats: stats,
            days: days,
            context: .init(sessionDurationMinutes: sessionDurationMinutes)
        ).filter { warning in
            warning.message.localizedCaseInsensitiveContains("crowded")
                || warning.message.localizedCaseInsensitiveContains("fewer than 3 slots")
        }
    }

    static func normalize(program: DynamicProgram, input: Input) -> (program: DynamicProgram, notes: [Note]) {
        var next = program
        var notes: [Note] = []
        for index in next.blocks.indices {
            let result = normalize(templates: next.blocks[index].weeklyTemplates, input: input)
            next.blocks[index].weeklyTemplates = result.templates
            notes.append(contentsOf: result.notes)
        }
        #if DEBUG
        for block in next.blocks {
            let leftover = crowdedOrThinWarnings(
                days: analyzerDays(from: block.weeklyTemplates),
                sessionDurationMinutes: input.sessionDurationMinutes
            )
            assert(leftover.isEmpty, "Fresh plan still has crowded/thin warnings: \(leftover.map(\.message))")
        }
        #endif
        return (next, notes)
    }

    static func normalize(
        templates: [BlockWeeklyTemplate],
        input: Input
    ) -> (templates: [BlockWeeklyTemplate], notes: [Note]) {
        var days = templates
        var notes: [Note] = []
        let limits = SessionBudget.limits(forSessionMinutes: input.sessionDurationMinutes)

        for index in days.indices {
            if isConditioning(days[index]) { continue }
            let trimmed = trimCrowdedStrengthDay(days[index], limits: limits)
            if trimmed.slots.map(\.id) != days[index].slots.map(\.id)
                || trimmed.slots.map(\.sets) != days[index].slots.map(\.sets) {
                notes.append(Note(message: "Trimmed “\(days[index].dayName)” to fit the session budget."))
            }
            days[index] = trimmed
        }

        var index = 0
        while index < days.count {
            if isConditioning(days[index]) {
                index += 1
                continue
            }
            let filled = fillThinStrengthDay(days[index], input: input, limits: limits)
            if filled.slots.count != days[index].slots.count {
                notes.append(Note(message: "Filled “\(days[index].dayName)” to at least 3 strength slots."))
                days[index] = filled
                index += 1
                continue
            }
            if strengthSlots(in: days[index]).count > 0, strengthSlots(in: days[index]).count < 3,
               let mergeIndex = adjacentSameFocusIndex(in: days, at: index) {
                days[mergeIndex] = merge(days[mergeIndex], with: days[index])
                notes.append(Note(message: "Merged thin day “\(days[index].dayName)” into “\(days[mergeIndex].dayName)”."))
                days.remove(at: index)
                continue
            }
            days[index] = filled
            index += 1
        }

        days = raiseWeeklyStrengthVolumeIfNeeded(days, limits: limits)
        return (days, notes)
    }

    // MARK: - Day classification

    private static func isConditioning(_ day: BlockWeeklyTemplate) -> Bool {
        SplitProposalProgramAnalyzer.isConditioningDay(
            name: day.dayName,
            focus: day.focus,
            slots: day.slots.map {
                .init(label: $0.label, targetMuscleNames: $0.targetMuscleNames, sets: $0.sets, isCardio: $0.modality == .cardio)
            }
        )
    }

    private static func strengthSlots(in day: BlockWeeklyTemplate) -> [SplitBuilderEditableSlot] {
        day.slots.filter { $0.modality != .cardio }
    }

    private static func strengthSets(in day: BlockWeeklyTemplate) -> Int {
        strengthSlots(in: day).reduce(0) { $0 + max(0, $1.sets) }
    }

    // MARK: - Crowded days

    private static func trimCrowdedStrengthDay(
        _ day: BlockWeeklyTemplate,
        limits: SessionBudget.Limits
    ) -> BlockWeeklyTemplate {
        var next = day
        var guardCounter = 0
        while (strengthSlots(in: next).count > limits.maxStrengthSlots
            || strengthSets(in: next) > limits.maxStrengthWorkingSets),
              guardCounter < 64 {
            guardCounter += 1
            if strengthSlots(in: next).count > limits.maxStrengthSlots,
               let removeIndex = lastRemovableAccessoryIndex(in: next) {
                next.slots.remove(at: removeIndex)
                continue
            }
            if strengthSets(in: next) > limits.maxStrengthWorkingSets,
               let reduceIndex = lastStrengthIndexWithSetsAbove(in: next, minimumSets: 2) {
                let slot = next.slots[reduceIndex]
                next.slots[reduceIndex] = slot.updatingSets(slot.sets - 1)
                continue
            }
            if strengthSets(in: next) > limits.maxStrengthWorkingSets,
               let removeIndex = lastRemovableAccessoryIndex(in: next) {
                next.slots.remove(at: removeIndex)
                continue
            }
            if strengthSets(in: next) > limits.maxStrengthWorkingSets,
               let reduceIndex = lastStrengthIndexWithSetsAbove(in: next, minimumSets: 1) {
                let slot = next.slots[reduceIndex]
                next.slots[reduceIndex] = slot.updatingSets(slot.sets - 1)
                continue
            }
            break
        }
        return next
    }

    private static func lastRemovableAccessoryIndex(in day: BlockWeeklyTemplate) -> Int? {
        let firstStrengthIndex = day.slots.firstIndex { $0.modality != .cardio }
        for index in day.slots.indices.reversed() {
            let slot = day.slots[index]
            guard slot.modality != .cardio else { continue }
            if index == firstStrengthIndex { continue }
            if isProtectedPatternSlot(slot, in: day) { continue }
            if isAccessorySlot(slot) { return index }
        }
        for index in day.slots.indices.reversed() {
            let slot = day.slots[index]
            guard slot.modality != .cardio else { continue }
            if index == firstStrengthIndex { continue }
            if isProtectedPatternSlot(slot, in: day) { continue }
            return index
        }
        return nil
    }

    private static func lastStrengthIndexWithSetsAbove(in day: BlockWeeklyTemplate, minimumSets: Int) -> Int? {
        for index in day.slots.indices.reversed() {
            let slot = day.slots[index]
            guard slot.modality != .cardio, slot.sets > minimumSets else { continue }
            if isAccessorySlot(slot) { return index }
        }
        for index in day.slots.indices.reversed() {
            let slot = day.slots[index]
            guard slot.modality != .cardio, slot.sets > minimumSets else { continue }
            return index
        }
        return nil
    }

    private static func isAccessorySlot(_ slot: SplitBuilderEditableSlot) -> Bool {
        let haystack = (slot.label + " " + (slot.suggestedExerciseName ?? "") + " " + slot.targetMuscleNames.joined(separator: " "))
            .lowercased()
        let tokens = [
            "raise", "curl", "extension", "fly", "flies", "calf", "calves", "crunch", "plank",
            "core", "isolation", "pushdown", "kickback", "shrug", "face pull"
        ]
        if tokens.contains(where: { haystack.contains($0) }) { return true }
        let isolationMuscles = Set([
            MuscleGroup.biceps.rawValue, MuscleGroup.triceps.rawValue, MuscleGroup.calves.rawValue,
            MuscleGroup.soleus.rawValue, MuscleGroup.core.rawValue, MuscleGroup.sideDelts.rawValue,
            MuscleGroup.rearDelts.rawValue, MuscleGroup.forearms.rawValue
        ].map { $0.lowercased() })
        let muscles = Set(slot.targetMuscleNames.map { $0.lowercased() })
        return !muscles.isEmpty && muscles.isSubset(of: isolationMuscles.union(Set([MuscleGroup.other.rawValue.lowercased()])))
    }

    private enum MovementPatternKind: String {
        case push, pull, hinge, squat
    }

    private static func patterns(for slot: SplitBuilderEditableSlot) -> Set<MovementPatternKind> {
        let haystack = (slot.label + " " + (slot.suggestedExerciseName ?? "") + " " + slot.targetMuscleNames.joined(separator: " "))
            .lowercased()
        var found: Set<MovementPatternKind> = []
        if haystack.contains("squat") || haystack.contains("quad") || haystack.contains("leg press") || haystack.contains("lunge") {
            found.insert(.squat)
        }
        if haystack.contains("hinge") || haystack.contains("deadlift") || haystack.contains("rdl")
            || haystack.contains("hamstring") || haystack.contains("glute") {
            found.insert(.hinge)
        }
        if haystack.contains("press") || haystack.contains("push") || haystack.contains("chest")
            || haystack.contains("dip") || (haystack.contains("delt") && haystack.contains("front")) {
            found.insert(.push)
        }
        if haystack.contains("row") || haystack.contains("pull") || haystack.contains("lat")
            || haystack.contains("chin") {
            found.insert(.pull)
        }
        let groups = ExerciseNameResolution.resolveMuscleGroups(from: slot.targetMuscleNames)
        if groups.contains(where: { [.chest, .upperChest, .lowerChest, .frontDelts, .triceps].contains($0) }) {
            found.insert(.push)
        }
        if groups.contains(where: { [.lats, .upperBack, .midBack, .rhomboids, .rearDelts, .biceps].contains($0) }) {
            found.insert(.pull)
        }
        if groups.contains(where: { [.quads, .hipFlexors].contains($0) }) {
            found.insert(.squat)
        }
        if groups.contains(where: { [.hamstrings, .glutes, .posteriorChain].contains($0) }) {
            found.insert(.hinge)
        }
        return found
    }

    private static func isProtectedPatternSlot(_ slot: SplitBuilderEditableSlot, in day: BlockWeeklyTemplate) -> Bool {
        let slotPatterns = patterns(for: slot)
        guard !slotPatterns.isEmpty else { return false }
        for pattern in slotPatterns {
            let owners = strengthSlots(in: day).filter { patterns(for: $0).contains(pattern) }
            if owners.count == 1 { return true }
        }
        return false
    }

    // MARK: - Thin days

    private static func fillThinStrengthDay(
        _ day: BlockWeeklyTemplate,
        input: Input,
        limits: SessionBudget.Limits
    ) -> BlockWeeklyTemplate {
        var next = day
        var usedNames = Set(
            next.slots.compactMap { $0.suggestedExerciseName?.lowercased() } + next.slots.map { $0.label.lowercased() }
        )
        while strengthSlots(in: next).count < 3, strengthSlots(in: next).count < limits.maxStrengthSlots {
            guard let slot = nextFillSlot(for: next, library: input.library, usedNames: usedNames) else { break }
            if let name = slot.suggestedExerciseName?.lowercased() { usedNames.insert(name) }
            usedNames.insert(slot.label.lowercased())
            if let finisherIndex = next.slots.lastIndex(where: { $0.modality == .cardio }) {
                next.slots.insert(slot, at: finisherIndex)
            } else {
                next.slots.append(slot)
            }
        }
        return next
    }

    private static func nextFillSlot(
        for day: BlockWeeklyTemplate,
        library: [Exercise],
        usedNames: Set<String>
    ) -> SplitBuilderEditableSlot? {
        let candidates = fillCandidates(for: day)
        let strengthLibrary = library
            .filter { $0.modality == .strength || $0.modality == .hybrid }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        for candidate in candidates {
            if usedNames.contains(candidate.defaultName.lowercased()) { continue }
            if let match = strengthLibrary.first(where: { $0.name.caseInsensitiveCompare(candidate.defaultName) == .orderedSame }) {
                return SplitBuilderEditableSlot(
                    label: candidate.label,
                    targetMuscleNames: match.targetedMuscles.map(\.rawValue),
                    sets: 3,
                    reps: "8-12",
                    suggestedExerciseName: match.name,
                    suggestedExerciseOverrideId: match.id
                )
            }
            return SplitBuilderEditableSlot(
                label: candidate.label,
                targetMuscleNames: candidate.muscles.map(\.rawValue),
                sets: 3,
                reps: "8-12",
                suggestedExerciseName: candidate.defaultName
            )
        }
        if let extra = strengthLibrary.first(where: { !usedNames.contains($0.name.lowercased()) }) {
            return SplitBuilderEditableSlot(
                label: extra.name,
                targetMuscleNames: extra.targetedMuscles.map(\.rawValue),
                sets: 3,
                reps: "8-12",
                suggestedExerciseName: extra.name,
                suggestedExerciseOverrideId: extra.id
            )
        }
        return nil
    }

    private struct FillCandidate {
        var label: String
        var defaultName: String
        var muscles: [MuscleGroup]
    }

    private static func fillCandidates(for day: BlockWeeklyTemplate) -> [FillCandidate] {
        let haystack = (day.dayName + " " + day.focus).lowercased()
        if haystack.contains("push") || haystack.contains("chest") {
            return [
                .init(label: "Horizontal press", defaultName: "Barbell Bench Press", muscles: [.chest]),
                .init(label: "Vertical press", defaultName: "Overhead Barbell Press", muscles: [.frontDelts, .triceps]),
                .init(label: "Incline press", defaultName: "Incline Dumbbell Press", muscles: [.upperChest]),
                .init(label: "Lateral delts", defaultName: "Lateral Raise", muscles: [.sideDelts])
            ]
        }
        if haystack.contains("pull") || haystack.contains("back") {
            return [
                .init(label: "Vertical pull", defaultName: "Pull-Up", muscles: [.lats]),
                .init(label: "Row", defaultName: "Bent-Over Barbell Row", muscles: [.upperBack]),
                .init(label: "Rear delts", defaultName: "Face Pull", muscles: [.rearDelts]),
                .init(label: "Biceps", defaultName: "Barbell Bicep Curl", muscles: [.biceps])
            ]
        }
        if haystack.contains("leg") || haystack.contains("lower") || haystack.contains("squat") {
            return [
                .init(label: "Squat", defaultName: "Back Squat (High Bar)", muscles: [.quads, .glutes]),
                .init(label: "Hinge", defaultName: "Romanian Deadlift", muscles: [.hamstrings, .glutes]),
                .init(label: "Leg curl", defaultName: "Lying Leg Curl", muscles: [.hamstrings]),
                .init(label: "Calves", defaultName: "Standing Calf Raise", muscles: [.calves])
            ]
        }
        return [
            .init(label: "Squat", defaultName: "Back Squat (High Bar)", muscles: [.quads, .glutes]),
            .init(label: "Horizontal press", defaultName: "Barbell Bench Press", muscles: [.chest]),
            .init(label: "Row", defaultName: "Bent-Over Barbell Row", muscles: [.upperBack]),
            .init(label: "Hinge", defaultName: "Romanian Deadlift", muscles: [.hamstrings, .glutes])
        ]
    }

    private static func adjacentSameFocusIndex(in days: [BlockWeeklyTemplate], at index: Int) -> Int? {
        let focus = baseFocus(days[index])
        if index > 0, !isConditioning(days[index - 1]), baseFocus(days[index - 1]) == focus {
            return index - 1
        }
        if index + 1 < days.count, !isConditioning(days[index + 1]), baseFocus(days[index + 1]) == focus {
            return index + 1
        }
        return nil
    }

    private static func baseFocus(_ day: BlockWeeklyTemplate) -> String {
        (day.dayName + " " + day.focus).lowercased()
            .replacingOccurrences(of: " a", with: "")
            .replacingOccurrences(of: " b", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func merge(_ target: BlockWeeklyTemplate, with source: BlockWeeklyTemplate) -> BlockWeeklyTemplate {
        var next = target
        let existing = Set(next.slots.map { ($0.suggestedExerciseName ?? $0.label).lowercased() })
        for slot in source.slots where slot.modality != .cardio {
            let key = (slot.suggestedExerciseName ?? slot.label).lowercased()
            if existing.contains(key) { continue }
            next.slots.append(slot.withNewSlotId())
        }
        return next
    }

    // MARK: - Weekly volume

    private static func raiseWeeklyStrengthVolumeIfNeeded(
        _ days: [BlockWeeklyTemplate],
        limits: SessionBudget.Limits
    ) -> [BlockWeeklyTemplate] {
        var next = days
        func weeklySets() -> Int {
            next.reduce(0) { $0 + strengthSets(in: $1) }
        }
        var guardCounter = 0
        while weeklySets() > 0, weeklySets() < 45, guardCounter < 80 {
            guardCounter += 1
            var bumped = false
            for dayIndex in next.indices where !isConditioning(next[dayIndex]) {
                if strengthSets(in: next[dayIndex]) >= limits.maxStrengthWorkingSets { continue }
                if let slotIndex = next[dayIndex].slots.firstIndex(where: { $0.modality != .cardio && $0.sets < 5 }) {
                    next[dayIndex].slots[slotIndex] = next[dayIndex].slots[slotIndex].updatingSets(
                        next[dayIndex].slots[slotIndex].sets + 1
                    )
                    bumped = true
                    break
                }
            }
            if bumped { continue }
            for dayIndex in next.indices where !isConditioning(next[dayIndex]) {
                if strengthSlots(in: next[dayIndex]).count >= limits.maxStrengthSlots { continue }
                if strengthSets(in: next[dayIndex]) + 3 > limits.maxStrengthWorkingSets { continue }
                var usedNames = Set(
                    next[dayIndex].slots.compactMap { $0.suggestedExerciseName?.lowercased() }
                        + next[dayIndex].slots.map { $0.label.lowercased() }
                )
                guard let slot = nextFillSlot(for: next[dayIndex], library: [], usedNames: usedNames) else { continue }
                if let finisherIndex = next[dayIndex].slots.lastIndex(where: { $0.modality == .cardio }) {
                    next[dayIndex].slots.insert(slot, at: finisherIndex)
                } else {
                    next[dayIndex].slots.append(slot)
                }
                bumped = true
                break
            }
            if !bumped { break }
        }
        return next
    }
}

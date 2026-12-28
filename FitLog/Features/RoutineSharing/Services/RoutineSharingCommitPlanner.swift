//
//  RoutineSharingCommitPlanner.swift
//  FitLog
//
//  Builds new workouts / programs from a confirmed preview. Does not persist.
//

import Foundation

enum RoutineSharingCommitPlanner {
    static func plan(
        preview: RoutineSharingPreview,
        library: [Exercise],
        existingWorkoutNames: [String],
        collisionResolution: RoutineSharingCollisionResolution?,
        programImportMode: RoutineSharingProgramImportMode? = nil
    ) throws -> RoutineSharingCommitPlan {
        if preview.requiresNameCollisionConfirmation, collisionResolution == nil {
            throw RoutineSharingError.nameCollisionNeedsConfirmation
        }
        if preview.requiresActiveProgramChoice, programImportMode == nil {
            throw RoutineSharingError.activeProgramChoiceRequired
        }

        var workingLibrary = library
        var customExercises: [Exercise] = []
        var resolvedByKey: [String: Exercise] = [:]

        for row in preview.mappingRows {
            switch row.decision {
            case .link(let exerciseID, let displayName):
                if let match = workingLibrary.first(where: { $0.id == exerciseID }) {
                    resolvedByKey[row.importedNameKey] = match
                } else {
                    let created = Exercise(
                        id: UUID(),
                        name: displayName,
                        description: "",
                        targetedMuscles: [.other],
                        isCustom: true
                    )
                    customExercises.append(created)
                    workingLibrary.append(created)
                    resolvedByKey[row.importedNameKey] = created
                }
            case .createCustom(let displayName):
                if let existing = workingLibrary.first(where: {
                    ExerciseNameResolution.normalizationKey($0.name)
                        == ExerciseNameResolution.normalizationKey(displayName)
                }) {
                    resolvedByKey[row.importedNameKey] = existing
                } else {
                    let created = Exercise(
                        id: UUID(),
                        name: displayName,
                        description: "",
                        targetedMuscles: [.other],
                        isCustom: true
                    )
                    customExercises.append(created)
                    workingLibrary.append(created)
                    resolvedByKey[row.importedNameKey] = created
                }
            }
        }

        var usedNames = Set(existingWorkoutNames.map { $0.lowercased() })
        var workouts: [Workout] = []
        var supersetsByWorkoutID: [UUID: [RoutineSupersetAssignment]] = [:]
        var templatesByDay: [(week: Int, day: RoutineSharingDay, workout: Workout)] = []

        for week in preview.document.weeks {
            for day in week.days {
                let uniqueName = uniqueName(day.name, used: &usedNames)
                let workout = makeWorkout(
                    name: uniqueName,
                    day: day,
                    resolvedByKey: resolvedByKey
                )
                workouts.append(workout)
                let assignments = RoutineSupersetAssignmentBuilder.assignments(
                    from: day.exercises,
                    workoutExercises: workout.exercises
                )
                if !assignments.isEmpty {
                    supersetsByWorkoutID[workout.id] = assignments
                }
                templatesByDay.append((week.weekIndex, day, workout))
            }
        }

        guard !workouts.isEmpty else { throw RoutineSharingError.nothingToImport }

        let program: DynamicProgram?
        let materialized: [UUID: UUID]
        let keepImportedProgram = preview.document.kind == .program
            && programImportMode != .importWorkoutsOnly
        if keepImportedProgram {
            let built = makeProgram(
                document: preview.document,
                templatesByDay: templatesByDay
            )
            program = built.program
            materialized = built.materialized
        } else {
            program = nil
            materialized = [:]
        }

        return RoutineSharingCommitPlan(
            customExercises: customExercises,
            workouts: workouts,
            program: program,
            materializedTemplateWorkoutIds: materialized,
            supersetsByWorkoutID: supersetsByWorkoutID,
            mappingRows: preview.mappingRows
        )
    }

    private static func makeWorkout(
        name: String,
        day: RoutineSharingDay,
        resolvedByKey: [String: Exercise]
    ) -> Workout {
        let slots: [TemplateSlot] = day.exercises.map { exercise in
            let key = ExerciseNameResolution.normalizationKey(exercise.name)
            let resolved = resolvedByKey[key]
            var slot = TemplateSlot(
                label: resolved?.name ?? exercise.name,
                targetedMuscles: resolved?.targetedMuscles.isEmpty == false
                    ? (resolved?.targetedMuscles ?? [.other])
                    : [.other],
                exerciseRole: resolved?.exerciseRole,
                movementPattern: resolved?.movementPattern,
                defaultExerciseId: resolved?.id,
                defaultRestTime: exercise.restSeconds ?? 90,
                recommendedSets: exercise.sets,
                recommendedReps: exercise.reps
            )
            return slot
        }
        var workout = Workout.fromLegacyTemplate(
            WorkoutTemplate(id: UUID(), name: name, slots: slots)
        )
        for (index, exercise) in day.exercises.enumerated() {
            guard workout.exercises.indices.contains(index) else { continue }
            if let weight = exercise.weight {
                let unit = (exercise.weightUnit ?? .lb).rawValue
                let config = [
                    RoutineSharingExportService.weightConfigKey: String(weight),
                    RoutineSharingExportService.weightUnitConfigKey: unit
                ]
                workout.exercises[index].configurationFields = [
                    RoutineSharingExportService.weightConfigKey,
                    RoutineSharingExportService.weightUnitConfigKey
                ]
                workout.exercises[index].recommendedConfigBySet = Array(
                    repeating: config,
                    count: exercise.sets
                )
            }
        }
        return workout
    }

    private static func makeProgram(
        document: RoutineSharingDocument,
        templatesByDay: [(week: Int, day: RoutineSharingDay, workout: Workout)]
    ) -> (program: DynamicProgram, materialized: [UUID: UUID]) {
        let weeks = Dictionary(grouping: templatesByDay, by: \.week)
        var materialized: [UUID: UUID] = [:]
        let blocks: [ProgramBlock] = weeks.keys.sorted().map { weekIndex in
            let items = weeks[weekIndex] ?? []
            let templates: [BlockWeeklyTemplate] = items.map { item in
                var slotIDs: [UUID] = []
                var slots: [SplitBuilderEditableSlot] = item.day.exercises.enumerated().map { _, exercise in
                    let slot = SplitBuilderEditableSlot(
                        label: exercise.name,
                        targetMuscleNames: [],
                        sets: exercise.sets,
                        reps: exercise.reps,
                        suggestedExerciseName: exercise.name,
                        restSeconds: exercise.restSeconds,
                        notes: exercise.notes
                    )
                    slotIDs.append(slot.id)
                    return slot
                }
                for (index, exercise) in item.day.exercises.enumerated() {
                    guard let label = exercise.supersetGroup else { continue }
                    let partners = item.day.exercises.enumerated().compactMap { other -> UUID? in
                        guard other.element.supersetGroup == label, other.offset != index else { return nil }
                        return slotIDs[other.offset]
                    }
                    guard !partners.isEmpty else { continue }
                    let memberCount = partners.count + 1
                    let sessionKind = RoutineSupersetAssignmentBuilder.sessionKind(
                        label: label,
                        memberCount: memberCount
                    )
                    slots[index].grouping = ExerciseGrouping(
                        kind: sessionKind == "circuit" ? .circuit : .superset,
                        partnerSlotIds: partners
                    )
                }
                let template = BlockWeeklyTemplate(
                    dayName: item.workout.name,
                    focus: item.day.name,
                    slots: slots
                )
                materialized[template.id] = item.workout.id
                return template
            }
            return ProgramBlock(
                name: "Week \(weekIndex)",
                focus: BlockFocus(kind: .general),
                durationWeeks: 1,
                weeklyTemplates: templates
            )
        }
        let sessions = document.sessionsPerWeek
            ?? min(max(1, document.weeks.map(\.days.count).max() ?? 1), 7)
        let program = DynamicProgram(
            name: document.name,
            blocks: blocks,
            defaultSessionsPerWeek: sessions
        )
        return (program, materialized)
    }

    private static func uniqueName(_ base: String, used: inout Set<String>) -> String {
        let trimmed = base.trimmingCharacters(in: .whitespacesAndNewlines)
        let seed = trimmed.isEmpty ? "Imported workout" : trimmed
        if used.insert(seed.lowercased()).inserted {
            return seed
        }
        var suffix = 2
        while true {
            let candidate = "\(seed) \(suffix)"
            if used.insert(candidate.lowercased()).inserted {
                return candidate
            }
            suffix += 1
        }
    }
}

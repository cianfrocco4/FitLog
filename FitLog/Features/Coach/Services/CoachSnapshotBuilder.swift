//
//  CoachSnapshotBuilder.swift
//  FitLog
//
//  Builds compact, deterministic Coach action-card grounding from live user data.
//

import Foundation

@MainActor
enum CoachSnapshotBuilder {
    static let maxCatalogExercises = 20
    static let maxSwapCandidates = 8
    static let maxExercisesPerMesocycleDay = 6
    static let maxSessionExercises = 12
    static let defaultMaxGroundingCharacters = 1_800

    static func buildGrounding(
        dataVM: DataManager,
        now: Date,
        calendar: Calendar,
        activeSession: WorkoutSession?,
        activeLimitations: [TrainingLimitation] = []
    ) -> CoachSnapshotGrounding {
        let session = resolvedActiveSession(activeSession, dataVM: dataVM)
        let todayWorkout = todaysWorkout(dataVM: dataVM, now: now, calendar: calendar)
        let hasActiveProgram = !dataVM.trainingProgram.cycleEntries.isEmpty || dataVM.dynamicProgramState != nil
        let mesoDays: [CoachSnapshotMesocycleDay]? = {
            guard hasActiveProgram else { return nil }
            return mesocycleDays(dataVM: dataVM, now: now, calendar: calendar)
        }()
        let programWorkouts = activeProgramWorkouts(
            dataVM: dataVM,
            now: now,
            calendar: calendar,
            mesoDays: mesoDays
        )

        let sessionRows = session.map { sessionExerciseRows($0, dataVM: dataVM) } ?? []
        let todayRows = todayWorkout.map { workoutExerciseRows($0, dataVM: dataVM) } ?? []
        let programRows = programWorkouts.flatMap { workoutExerciseRows($0, dataVM: dataVM) }

        var required: [CoachSnapshotExerciseRef] = []
        var seen = Set<UUID>()
        appendUnique(sessionRows.map(\.ref), into: &required, seen: &seen)
        appendUnique(todayRows.map(\.ref), into: &required, seen: &seen)
        appendUnique(
            programRows.map(\.ref).sorted { lhs, rhs in
                if lhs.name != rhs.name { return lhs.name < rhs.name }
                return lhs.exerciseId.uuidString < rhs.exerciseId.uuidString
            },
            into: &required,
            seen: &seen
        )

        let swapCandidates = swapCandidateCatalog(
            dataVM: dataVM,
            seedRows: sessionRows + todayRows + programRows,
            excluding: seen,
            activeLimitations: activeLimitations
        )

        var catalog = required
        if catalog.count > maxCatalogExercises {
            catalog = Array(catalog.prefix(maxCatalogExercises))
        }
        for candidate in swapCandidates where catalog.count < maxCatalogExercises {
            if seen.insert(candidate.exerciseId).inserted {
                catalog.append(candidate)
            }
        }

        let sessionLoads: [CoachSnapshotSessionLoad]? = {
            guard session != nil else { return nil }
            return Array(sessionRows.prefix(maxSessionExercises).map(\.load))
        }()

        return CoachSnapshotGrounding(
            catalog: catalog,
            swapCandidates: swapCandidates,
            todayExerciseIds: todayRows.map(\.ref.exerciseId),
            activeSessionLoads: sessionLoads,
            mesocycleDays: mesoDays
        )
    }

    static func serializedGrounding(
        dataVM: DataManager,
        now: Date,
        calendar: Calendar,
        activeSession: WorkoutSession?,
        maxCharacters: Int = defaultMaxGroundingCharacters,
        activeLimitations: [TrainingLimitation] = []
    ) -> String {
        let grounding = buildGrounding(
            dataVM: dataVM,
            now: now,
            calendar: calendar,
            activeSession: activeSession,
            activeLimitations: activeLimitations
        )
        return CoachSnapshotGroundingCodec.serialize(grounding, maxCharacters: max(0, maxCharacters))
    }

    // MARK: - Session / workouts

    private static func resolvedActiveSession(
        _ injected: WorkoutSession?,
        dataVM: DataManager
    ) -> WorkoutSession? {
        if let injected {
            return injected.endTime == nil ? injected : nil
        }
        guard let stored = dataVM.sessionStore.loadActiveSession(), stored.endTime == nil else {
            return nil
        }
        return stored
    }

    private static func todaysWorkout(
        dataVM: DataManager,
        now: Date,
        calendar: Calendar
    ) -> Workout? {
        let resolved = resolvePlanDay(date: now, now: now, calendar: calendar, dataVM: dataVM)
        guard case .workout(let ref) = resolved else { return nil }
        return dataVM.workout(id: ref.libraryWorkoutId)
    }

    private static func activeProgramWorkouts(
        dataVM: DataManager,
        now: Date,
        calendar: Calendar,
        mesoDays: [CoachSnapshotMesocycleDay]?
    ) -> [Workout] {
        var seen = Set<UUID>()
        var workouts: [Workout] = []
        func appendWorkout(id: UUID) {
            guard seen.insert(id).inserted, let workout = dataVM.workout(id: id) else { return }
            workouts.append(workout)
        }
        for ref in dataVM.trainingProgram.cycleEntries {
            appendWorkout(id: ref.libraryWorkoutId)
        }
        if mesoDays != nil {
            for date in TrainingProgramState.orderedCalendarDaysInWeek(containing: now, calendar: calendar) {
                if case .workout(let ref) = resolvePlanDay(date: date, now: now, calendar: calendar, dataVM: dataVM) {
                    appendWorkout(id: ref.libraryWorkoutId)
                }
            }
        }
        return workouts
    }

    /// Plan-tab rules without `resolvedScheduleDay`'s `Date()` clock or block-transition side effects.
    private static func resolvePlanDay(
        date: Date,
        now: Date,
        calendar: Calendar,
        dataVM: DataManager
    ) -> ResolvedScheduleDay {
        let todayStart = calendar.startOfDay(for: now)
        let dateStart = calendar.startOfDay(for: date)
        if dateStart < todayStart {
            let key = TrainingProgramState.dayKey(for: date, calendar: calendar)
            if let overridden = dataVM.trainingProgram.resolvedPastDayOverride(dayKey: key) {
                return overridden
            }
            if let frozen = dataVM.trainingProgram.frozenCalendarDays[key] {
                return frozen.asResolved()
            }
            return .unscheduled
        }

        let engine = TrainingScheduleEngine(calendar: calendar)
        if let overridden = engine.resolveOverriddenDay(date: date, program: dataVM.trainingProgram) {
            return overridden
        }

        if let dyn = dataVM.dynamicProgramState {
            let resolved = PeriodizationEngine(calendar: calendar).resolvedTemplateDay(on: date, state: dyn)
            switch resolved {
            case .rest:
                return .rest
            case .unscheduled:
                return .unscheduled
            case .training(let template), .flex(let template):
                if let workoutId = dyn.materializedTemplateWorkoutIds[template.id] {
                    return .workout(.workout(workoutId))
                }
                return .unscheduled
            }
        }

        return engine.defaultPlan(for: date, program: dataVM.trainingProgram)
    }

    struct ExerciseRow {
        var ref: CoachSnapshotExerciseRef
        var load: CoachSnapshotSessionLoad
        var muscles: [MuscleGroup]
    }

    private static func sessionExerciseRows(_ session: WorkoutSession, dataVM: DataManager) -> [ExerciseRow] {
        session.exerciseLogs.compactMap { log in
            guard let exerciseId = log.workoutExercise.exerciseId,
                  let exercise = verifiedExercise(exerciseId, dataVM: dataVM)
            else { return nil }
            let name = dataVM.displayName(for: log.workoutExercise)
            let working = log.loggedSets.filter(\.countsTowardLoadPRMetrics)
            let last = working.last
            let weight: Double? = {
                guard let last, last.weight.isFinite, last.weight > 0 else { return nil }
                return last.weight
            }()
            let ref = CoachSnapshotExerciseRef(exerciseId: exercise.id, name: name.isEmpty ? exercise.name : name)
            let load = CoachSnapshotSessionLoad(
                exerciseId: exercise.id,
                name: ref.name,
                workingWeightLb: weight,
                workingSets: working.count,
                reps: last?.reps,
                targetReps: log.workoutExercise.recommendedReps,
                recommendedSets: log.workoutExercise.recommendedSets
            )
            return ExerciseRow(ref: ref, load: load, muscles: exercise.targetedMuscles)
        }
    }

    private static func workoutExerciseRows(_ workout: Workout, dataVM: DataManager) -> [ExerciseRow] {
        workout.exercises.compactMap { row in
            guard let exerciseId = row.exerciseId,
                  let exercise = verifiedExercise(exerciseId, dataVM: dataVM)
            else { return nil }
            let name = dataVM.displayName(for: row)
            let ref = CoachSnapshotExerciseRef(exerciseId: exercise.id, name: name.isEmpty ? exercise.name : name)
            let load = CoachSnapshotSessionLoad(
                exerciseId: exercise.id,
                name: ref.name,
                workingWeightLb: nil,
                workingSets: 0,
                reps: nil,
                targetReps: row.recommendedReps,
                recommendedSets: row.recommendedSets
            )
            return ExerciseRow(ref: ref, load: load, muscles: exercise.targetedMuscles)
        }
    }

    private static func verifiedExercise(_ id: UUID, dataVM: DataManager) -> Exercise? {
        dataVM.globalExercises.first { $0.id == id }
    }

    private static func appendUnique(
        _ refs: [CoachSnapshotExerciseRef],
        into catalog: inout [CoachSnapshotExerciseRef],
        seen: inout Set<UUID>
    ) {
        for ref in refs where seen.insert(ref.exerciseId).inserted {
            catalog.append(ref)
        }
    }

    // MARK: - Swap catalog

    static func swapCandidateCatalog(
        dataVM: DataManager,
        seedRows: [ExerciseRow],
        excluding: Set<UUID>,
        activeLimitations: [TrainingLimitation] = []
    ) -> [CoachSnapshotExerciseRef] {
        var muscles = Set<MuscleGroup>()
        for row in seedRows {
            for muscle in row.muscles.prefix(4) {
                muscles.insert(muscle)
            }
        }
        guard !muscles.isEmpty else { return [] }

        let ranked = dataVM.globalExercises
            .filter { exercise in
                !excluding.contains(exercise.id)
                    && exercise.targetedMuscles.contains(where: { muscles.contains($0) })
                    && !LimitationActiveLookup.isAvoid(
                        LimitationExerciseMatcher.match(
                            exercise: exercise,
                            displayName: dataVM.resolvedDisplayName(for: exercise),
                            limitations: activeLimitations
                        )
                    )
            }
            .sorted { lhs, rhs in
                if lhs.name != rhs.name { return lhs.name < rhs.name }
                return lhs.id.uuidString < rhs.id.uuidString
            }

        return Array(ranked.prefix(maxSwapCandidates)).map { exercise in
            CoachSnapshotExerciseRef(
                exerciseId: exercise.id,
                name: dataVM.resolvedDisplayName(for: exercise)
            )
        }
    }

    /// Test seam for S7: same avoid-filter as the live swap catalog.
    static func swapCandidateCatalog(
        library: [Exercise],
        displayName: (Exercise) -> String,
        seedMuscles: [MuscleGroup],
        excluding: Set<UUID>,
        activeLimitations: [TrainingLimitation] = []
    ) -> [CoachSnapshotExerciseRef] {
        var muscles = Set(seedMuscles)
        guard !muscles.isEmpty else { return [] }
        let ranked = library
            .filter { exercise in
                !excluding.contains(exercise.id)
                    && exercise.targetedMuscles.contains(where: { muscles.contains($0) })
                    && !LimitationActiveLookup.isAvoid(
                        LimitationExerciseMatcher.match(
                            exercise: exercise,
                            displayName: displayName(exercise),
                            limitations: activeLimitations
                        )
                    )
            }
            .sorted { lhs, rhs in
                if lhs.name != rhs.name { return lhs.name < rhs.name }
                return lhs.id.uuidString < rhs.id.uuidString
            }
        return Array(ranked.prefix(maxSwapCandidates)).map { exercise in
            CoachSnapshotExerciseRef(
                exerciseId: exercise.id,
                name: displayName(exercise)
            )
        }
    }

    // MARK: - Mesocycle

    private static func mesocycleDays(
        dataVM: DataManager,
        now: Date,
        calendar: Calendar
    ) -> [CoachSnapshotMesocycleDay] {
        let weekDays = TrainingProgramState.orderedCalendarDaysInWeek(containing: now, calendar: calendar)
        return weekDays.compactMap { date in
            let weekday = calendar.component(.weekday, from: date)
            let dayIndex = weekday - 1
            guard (0...6).contains(dayIndex) else { return nil }
            let dayKey = CoachSnapshotPOSIX.isoDayKey(for: date, timeZone: calendar.timeZone)
            guard CoachActionPOSIX.isValidISODayKey(dayKey) else { return nil }

            switch resolvePlanDay(date: date, now: now, calendar: calendar, dataVM: dataVM) {
            case .rest:
                return CoachSnapshotMesocycleDay(
                    dayIndex: dayIndex,
                    dayKey: dayKey,
                    focusLabel: "Rest Day",
                    isRestDay: true
                )
            case .unscheduled:
                return CoachSnapshotMesocycleDay(
                    dayIndex: dayIndex,
                    dayKey: dayKey,
                    focusLabel: "Off",
                    isRestDay: false
                )
            case .workout(let ref):
                let workout = dataVM.workout(id: ref.libraryWorkoutId)
                let rows = workout.map { workoutExerciseRows($0, dataVM: dataVM) } ?? []
                let ids = Array(rows.prefix(maxExercisesPerMesocycleDay).map(\.ref.exerciseId))
                let sets = workout?.exercises.reduce(0) { $0 + $1.recommendedSets } ?? 0
                return CoachSnapshotMesocycleDay(
                    dayIndex: dayIndex,
                    dayKey: dayKey,
                    focusLabel: dataVM.planLabel(for: ref),
                    isRestDay: false,
                    exerciseIds: ids,
                    setsCount: sets
                )
            }
        }
        .sorted { $0.dayIndex < $1.dayIndex }
    }
}

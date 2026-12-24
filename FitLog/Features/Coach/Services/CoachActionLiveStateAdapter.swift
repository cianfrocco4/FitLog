//
//  CoachActionLiveStateAdapter.swift
//  FitLog
//
//  Snapshots live workout / program state for Coach action validation and writes
//  applied mutations back into the in-progress session and active program.
//

import Foundation

@MainActor
enum CoachActionLiveStateAdapter {
    static func validationContext(
        dataVM: DataManager,
        currentVM: CurrentWorkoutSessionViewModel?,
        displayUnit: WeightDisplayUnit,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> CoachActionValidationContext {
        let catalog = Dictionary(dataVM.globalExercises.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        let sessionSnapshots = currentVM.flatMap { Self.sessionExerciseSnapshots(session: $0.currentSession, dataVM: dataVM) }
        // today_workout mutations stay session-scoped so library templates remain untouched.
        let todaySnapshots = sessionSnapshots
        let mesocycle = mesocycleDaySnapshots(dataVM: dataVM, now: now, calendar: calendar)
        var programExercises: [String: [CoachActionExerciseSnapshot]] = [:]
        if let mesocycle {
            for day in mesocycle {
                if let key = day.dayKey {
                    programExercises[key] = day.exercises
                }
            }
        }

        return CoachActionValidationContext(
            exercisesById: catalog,
            activeSessionExercises: sessionSnapshots,
            todayWorkoutExercises: todaySnapshots,
            programDayExercisesByKey: programExercises,
            mesocycleDays: mesocycle,
            displayUnit: displayUnit
        )
    }

    static func mutableState(
        dataVM: DataManager,
        currentVM: CurrentWorkoutSessionViewModel?,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> CoachActionMutableState {
        let names = Dictionary(dataVM.globalExercises.map { ($0.id, $0.name) }, uniquingKeysWith: { _, latest in latest })
        let sessionRows = currentVM.flatMap { Self.sessionPrescriptions(session: $0.currentSession, dataVM: dataVM) }
        let todayPrescriptions = sessionRows
        let template = templatePrescriptions(dataVM: dataVM, currentVM: currentVM)
        let days = mesocycleDayRecords(dataVM: dataVM, now: now, calendar: calendar) ?? []

        return CoachActionMutableState(
            activeSession: sessionRows.map { CoachActionSessionState(exercises: $0) },
            todayWorkout: todayPrescriptions.map { CoachActionSessionState(exercises: $0) },
            template: template.map { CoachActionTemplateState(exercises: $0) },
            mesocycleDays: days,
            exerciseNamesById: names
        )
    }

    static func captureLiveSnapshot(
        dataVM: DataManager,
        currentVM: CurrentWorkoutSessionViewModel?
    ) -> CoachActionLiveSnapshot {
        CoachActionLiveSnapshot(
            session: currentVM?.currentSession,
            workouts: dataVM.userWorkouts,
            dynamicProgramState: dataVM.dynamicProgramState,
            trainingProgram: dataVM.trainingProgram
        )
    }

    static func restoreLiveSnapshot(
        _ snapshot: CoachActionLiveSnapshot,
        dataVM: DataManager,
        currentVM: CurrentWorkoutSessionViewModel?
    ) -> Bool {
        if let session = snapshot.session {
            guard currentVM?.isInProgress == true,
                  currentVM?.currentSession?.id == session.id
            else { return false }
            currentVM?.replaceCurrentSessionForCoachAction(
                mergingLaterLoggedSets(from: currentVM?.currentSession, onto: session)
            )
        }
        for workout in snapshot.workouts {
            if dataVM.workout(id: workout.id) != workout {
                dataVM.updateWorkout(workout)
            }
        }
        if dataVM.dynamicProgramState != snapshot.dynamicProgramState {
            dataVM.setDynamicProgramState(snapshot.dynamicProgramState)
        }
        if dataVM.trainingProgram != snapshot.trainingProgram {
            dataVM.trainingProgram = snapshot.trainingProgram
            dataVM.saveTrainingProgram()
        }
        return true
    }

    private static func mergingLaterLoggedSets(
        from current: WorkoutSession?,
        onto snapshot: WorkoutSession
    ) -> WorkoutSession {
        guard let current, current.id == snapshot.id else { return snapshot }
        var restored = snapshot
        for index in restored.exerciseLogs.indices {
            let logId = restored.exerciseLogs[index].id
            guard let exerciseId = restored.exerciseLogs[index].workoutExercise.exerciseId,
                  let live = current.exerciseLogs.first(where: { $0.id == logId }),
                  live.workoutExercise.exerciseId == exerciseId
            else { continue }
            let known = Set(restored.exerciseLogs[index].loggedSets.map(\.id))
            let later = live.loggedSets.filter { !known.contains($0.id) }
            restored.exerciseLogs[index].loggedSets.append(contentsOf: later)
        }
        return restored
    }

    /// Swaps the live schedule for two weekdays when a `swap_days` card leaves
    /// visible mesocycle content unchanged, such as two identical prescriptions.
    static func swapLiveScheduleDays(
        dayIndex: Int,
        swapWithDayIndex: Int,
        dataVM: DataManager,
        now: Date = Date(),
        calendar: Calendar = .current
    ) {
        let firstDate = dateForWeekday(dayIndex, containing: now, calendar: calendar)
        let secondDate = dateForWeekday(swapWithDayIndex, containing: now, calendar: calendar)
        let firstKey = TrainingProgramState.dayKey(for: firstDate, calendar: calendar)
        let secondKey = TrainingProgramState.dayKey(for: secondDate, calendar: calendar)
        let firstDay = liveScheduleDay(for: firstDate, dataVM: dataVM, calendar: calendar)
        let secondDay = liveScheduleDay(for: secondDate, dataVM: dataVM, calendar: calendar)
        // Two rest/unscheduled days already look identical; do not pin them as rest.
        if !isWorkout(firstDay), !isWorkout(secondDay) {
            return
        }
        let firstDisplayed = displayedScheduleDay(for: firstDate, dayKey: firstKey, live: firstDay, dataVM: dataVM, calendar: calendar)
        let secondDisplayed = displayedScheduleDay(for: secondDate, dayKey: secondKey, live: secondDay, dataVM: dataVM, calendar: calendar)
        applyScheduleDay(secondDay, dayKey: firstKey, dataVM: dataVM)
        applyScheduleDay(firstDay, dayKey: secondKey, dataVM: dataVM)
        persistExistingFrozenSchedule(secondDisplayed, date: firstDate, dayKey: firstKey, dataVM: dataVM, calendar: calendar)
        persistExistingFrozenSchedule(firstDisplayed, date: secondDate, dayKey: secondKey, dataVM: dataVM, calendar: calendar)
    }

    /// Plan shows frozen history for past days, or unscheduled when no snapshot exists.
    private static func displayedScheduleDay(
        for date: Date,
        dayKey: String,
        live: ResolvedScheduleDay,
        dataVM: DataManager,
        calendar: Calendar
    ) -> ResolvedScheduleDay {
        let todayStart = calendar.startOfDay(for: Date())
        guard calendar.startOfDay(for: date) < todayStart else { return live }
        if let overridden = dataVM.trainingProgram.resolvedPastDayOverride(dayKey: dayKey) {
            return overridden
        }
        if let frozen = dataVM.trainingProgram.frozenCalendarDays[dayKey] {
            return frozen.asResolved()
        }
        return .unscheduled
    }

    /// Update frozen Plan history only when that past day already had a snapshot.
    private static func persistExistingFrozenSchedule(
        _ day: ResolvedScheduleDay,
        date: Date,
        dayKey: String,
        dataVM: DataManager,
        calendar: Calendar
    ) {
        let todayStart = calendar.startOfDay(for: Date())
        guard calendar.startOfDay(for: date) < todayStart else { return }
        guard dataVM.trainingProgram.frozenCalendarDays[dayKey] != nil else { return }
        var program = dataVM.trainingProgram
        program.frozenCalendarDays[dayKey] = FrozenPlanDay(resolved: day)
        dataVM.trainingProgram = program
        dataVM.saveTrainingProgram()
    }

    private static func isWorkout(_ day: ResolvedScheduleDay) -> Bool {
        if case .workout = day { return true }
        return false
    }

    private static func applyScheduleDay(
        _ day: ResolvedScheduleDay,
        dayKey: String,
        dataVM: DataManager
    ) {
        switch day {
        case .workout(let ref):
            dataVM.setTrainingDayOverride(dayKey: dayKey, intent: .workout, planRef: ref)
        case .rest:
            dataVM.setTrainingDayOverride(dayKey: dayKey, intent: .rest)
        case .unscheduled:
            dataVM.clearTrainingDayOverride(dayKey: dayKey)
        }
    }

    @discardableResult
    static func writeBack(
        _ state: CoachActionMutableState,
        dataVM: DataManager,
        currentVM: CurrentWorkoutSessionViewModel?,
        now: Date = Date(),
        calendar: Calendar = .current,
        weeklyDayKey: String? = nil
    ) -> Bool {
        if let weeklyDayKey {
            // Day-scoped: clone the scheduled workout onto this calendar day only.
            // The shared library workout and weekly template stay unchanged.
            guard !weeklyDayKey.isEmpty,
                  let day = state.mesocycleDays.first(where: { $0.dayKey == weeklyDayKey }),
                  !day.isRestDay
            else { return false }

            let date = dateForWeekday(day.dayIndex, containing: now, calendar: calendar)
            let resolvedKey = TrainingProgramState.dayKey(for: date, calendar: calendar)
            guard resolvedKey == weeklyDayKey,
                  let scheduledId = liveWorkoutId(for: date, dataVM: dataVM, calendar: calendar),
                  let source = dataVM.workout(id: scheduledId)
            else { return false }

            let cloneName = dataVM.uniqueWorkoutName("\(source.name) · \(weeklyDayKey)")
            let cloneId = dataVM.createWorkout(name: cloneName)
            var clone = clonedWorkout(source, id: cloneId, name: cloneName)
            applyPrescriptions(day.exercises, to: &clone, dataVM: dataVM)
            dataVM.updateWorkout(clone)
            dataVM.setTrainingDayOverride(dayKey: weeklyDayKey, intent: .workout, planRef: .workout(cloneId))

            let todayKey = TrainingProgramState.dayKey(for: now, calendar: calendar)
            if weeklyDayKey == todayKey,
               var session = currentVM?.currentSession,
               session.endTime == nil,
               sessionMatchesScheduledWorkout(session, workoutId: scheduledId) {
                applyWeeklyDayToSession(
                    previous: prescriptions(from: source, dataVM: dataVM),
                    next: day.exercises,
                    session: &session
                )
                session.sessionPlanOrigin = .workout(cloneId)
                currentVM?.replaceCurrentSessionForCoachAction(session)
            }
            return true
        }
        let live = mutableState(dataVM: dataVM, currentVM: currentVM, now: now, calendar: calendar)

        if state.activeSession != live.activeSession,
           let sessionState = state.activeSession,
           var session = currentVM?.currentSession,
           session.endTime == nil {
            applyPrescriptions(sessionState.exercises, to: &session, dataVM: dataVM)
            currentVM?.replaceCurrentSessionForCoachAction(session)
        }

        if state.todayWorkout != live.todayWorkout, let todayState = state.todayWorkout {
            if var session = currentVM?.currentSession, session.endTime == nil {
                applyPrescriptions(todayState.exercises, to: &session, dataVM: dataVM)
                currentVM?.replaceCurrentSessionForCoachAction(session)
            }
        }

        if let templateState = state.template,
           templateState != live.template,
           let libraryId = templateLibraryWorkoutId(dataVM: dataVM, currentVM: currentVM),
           var workout = dataVM.workout(id: libraryId) {
            applyPrescriptions(templateState.exercises, to: &workout, dataVM: dataVM)
            dataVM.updateWorkout(workout)
        }

        if state.mesocycleDays != live.mesocycleDays {
            writeBackMesocycle(state.mesocycleDays, previous: live.mesocycleDays, dataVM: dataVM, now: now, calendar: calendar)
        }
        return true
    }

    /// Updates only the lifts the weekly proposal changed, matching the live
    /// session by exercise id. Logged sets stay put, including after a mid-session swap.
    private static func applyWeeklyDayToSession(
        previous: [CoachActionPrescription],
        next: [CoachActionPrescription],
        session: inout WorkoutSession
    ) {
        var claimedLogIndexes = Set<Int>()
        for (index, after) in next.enumerated() {
            guard previous.indices.contains(index) else { continue }
            let before = previous[index]
            guard before != after else { continue }
            guard let logIndex = session.exerciseLogs.indices.first(where: { candidate in
                !claimedLogIndexes.contains(candidate)
                    && session.exerciseLogs[candidate].workoutExercise.exerciseId == before.exerciseId
            }) else { continue }
            claimedLogIndexes.insert(logIndex)

            var log = session.exerciseLogs[logIndex]
            if before.exerciseId != after.exerciseId, !log.loggedSets.isEmpty {
                continue
            }
            let priorSets = log.workoutExercise.recommendedSets
            let priorReps = log.workoutExercise.recommendedReps
            applyWeeklyPrescription(after, to: &log.workoutExercise)
            if let workoutIndex = session.workout.exercises.firstIndex(where: { $0.id == log.workoutExercise.id }) {
                applyWeeklyPrescription(after, to: &session.workout.exercises[workoutIndex])
            }
            if before.exerciseId != after.exerciseId {
                // Drop the previous lift's templates. Do not rebuild them at 0 lb;
                // the logger can use the replacement exercise's own history.
                log.prefilledSets = []
                log.prefilledSetCursor = 0
                session.activeExerciseIds = session.activeExerciseIds.map {
                    $0 == before.exerciseId ? after.exerciseId : $0
                }
                session.completedExerciseIds.removeAll { $0 == before.exerciseId }
            } else if priorSets != after.sets || priorReps != after.reps {
                refreshWeeklyPrefill(after, log: &log)
            }
            session.exerciseLogs[logIndex] = log
        }
    }

    /// Rebuilds prefills only when this log already has a load to keep.
    /// Plan rows often carry a parsed rep target and no weight, and `applyPrefill`
    /// would otherwise write 0 lb templates over the exercise's history.
    private static func refreshWeeklyPrefill(_ row: CoachActionPrescription, log: inout ExerciseLog) {
        let lastWorking = log.loggedSets.last(where: \.countsTowardRecommendedSets)
        // Logging a warm-up advances the cursor, so the next working template may
        // already sit behind it. If every template was passed and no working set
        // is logged yet, the next set should keep the first working template.
        let upcoming = log.prefilledSets.dropFirst(min(log.prefilledSetCursor, log.prefilledSets.count))
            .first(where: \.countsTowardRecommendedSets)
            ?? log.prefilledSets.first(where: \.countsTowardRecommendedSets)
        let weight = row.targetWeightLb ?? lastWorking?.weight ?? upcoming?.weight
        let reps = row.targetReps ?? lastWorking?.reps ?? upcoming?.reps
        guard let weight, let reps, reps > 0 else { return }
        var seeded = row
        seeded.targetWeightLb = weight
        seeded.targetReps = reps
        applyPrefill(seeded, to: &log)
    }

    private static func applyWeeklyPrescription(_ row: CoachActionPrescription, to exercise: inout WorkoutExercise) {
        if exercise.exerciseId != row.exerciseId {
            exercise.resolution = .concrete(
                ExerciseSnapshot(exerciseId: row.exerciseId, nameAtTimeOfLog: row.exerciseName)
            )
        }
        exercise.recommendedSets = max(1, row.sets)
        if !row.reps.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            exercise.recommendedReps = row.reps
        }
    }

    private static func sessionMatchesScheduledWorkout(_ session: WorkoutSession, workoutId: UUID) -> Bool {
        if let origin = session.sessionPlanOrigin {
            return origin.libraryWorkoutId == workoutId
        }
        return session.workout.id == workoutId
    }

    private static func clonedWorkout(_ workout: Workout, id: UUID, name: String) -> Workout {
        var slotMap: [UUID: UUID] = [:]
        let exercises = workout.exercises.map { row -> WorkoutExercise in
            let newId = UUID()
            if let slot = workout.templateSlotIdByWorkoutExerciseId[row.id] ?? row.templateSlotId {
                slotMap[newId] = slot
            }
            var copy = WorkoutExercise(
                id: newId,
                resolution: row.resolution,
                defaultRestTime: row.defaultRestTime,
                recommendedSets: row.recommendedSets,
                recommendedReps: row.recommendedReps,
                configurationFields: row.configurationFields,
                recommendedConfigBySet: row.recommendedConfigBySet,
                cardioPrescription: row.cardioPrescription
            )
            copy.originSlotId = row.originSlotId
            return copy
        }
        return Workout(
            id: id,
            name: name,
            exercises: exercises,
            templateSlotIdByWorkoutExerciseId: slotMap,
            workoutKind: workout.workoutKind
        )
    }

    // MARK: - Snapshots

    private static func sessionExerciseSnapshots(
        session: WorkoutSession?,
        dataVM: DataManager
    ) -> [CoachActionExerciseSnapshot]? {
        guard let session, session.endTime == nil else { return nil }
        return session.exerciseLogs.compactMap { log in
            exerciseSnapshot(from: log, dataVM: dataVM)
        }
    }

    private static func sessionPrescriptions(
        session: WorkoutSession?,
        dataVM: DataManager
    ) -> [CoachActionPrescription]? {
        guard let session, session.endTime == nil else { return nil }
        return session.exerciseLogs.compactMap { log in
            prescription(from: log.workoutExercise, log: log, dataVM: dataVM)
        }
    }

    private static func todayWorkoutSnapshots(
        dataVM: DataManager,
        now: Date,
        calendar: Calendar
    ) -> [CoachActionExerciseSnapshot]? {
        guard let workout = todayLibraryWorkout(dataVM: dataVM, now: now, calendar: calendar) else { return nil }
        return workout.exercises.compactMap { we in
            guard let exerciseId = we.exerciseId else { return nil }
            return CoachActionExerciseSnapshot(
                exerciseId: exerciseId,
                name: dataVM.displayName(for: we),
                workingWeightLb: nil,
                reps: Int(we.recommendedReps),
                sets: we.recommendedSets,
                recommendedReps: we.recommendedReps
            )
        }
    }

    private static func todayWorkoutPrescriptions(
        dataVM: DataManager,
        now: Date,
        calendar: Calendar
    ) -> [CoachActionPrescription]? {
        guard let workout = todayLibraryWorkout(dataVM: dataVM, now: now, calendar: calendar) else { return nil }
        return prescriptions(from: workout, dataVM: dataVM)
    }

    private static func templatePrescriptions(
        dataVM: DataManager,
        currentVM: CurrentWorkoutSessionViewModel?
    ) -> [CoachActionPrescription]? {
        guard let libraryId = templateLibraryWorkoutId(dataVM: dataVM, currentVM: currentVM),
              let workout = dataVM.workout(id: libraryId)
        else { return nil }
        return prescriptions(from: workout, dataVM: dataVM)
    }

    private static func mesocycleDaySnapshots(
        dataVM: DataManager,
        now: Date,
        calendar: Calendar
    ) -> [CoachActionMesocycleDaySnapshot]? {
        mesocycleDayRecords(dataVM: dataVM, now: now, calendar: calendar)?.map { day in
            CoachActionMesocycleDaySnapshot(
                dayIndex: day.dayIndex,
                dayKey: day.dayKey,
                dayName: day.dayName,
                focusLabel: day.focusLabel,
                isRestDay: day.isRestDay,
                exercises: day.exercises.map { row in
                    CoachActionExerciseSnapshot(
                        exerciseId: row.exerciseId,
                        name: row.exerciseName,
                        workingWeightLb: row.targetWeightLb,
                        reps: row.targetReps ?? Int(row.reps),
                        sets: row.sets,
                        recommendedReps: row.reps,
                        rpe: row.targetRPE
                    )
                }
            )
        }
    }

    private static func mesocycleDayRecords(
        dataVM: DataManager,
        now: Date,
        calendar: Calendar
    ) -> [CoachActionMesocycleDayRecord]? {
        if let state = dataVM.dynamicProgramState {
            return dynamicProgramDayRecords(state: state, dataVM: dataVM, now: now, calendar: calendar)
        }
        if !dataVM.trainingProgram.cycleEntries.isEmpty {
            return trainingProgramDayRecords(dataVM: dataVM, now: now, calendar: calendar)
        }
        return nil
    }

    private static func dynamicProgramDayRecords(
        state: DynamicProgramState,
        dataVM: DataManager,
        now: Date,
        calendar: Calendar
    ) -> [CoachActionMesocycleDayRecord] {
        let engine = PeriodizationEngine(calendar: calendar)
        return (0..<7).map { dayIndex in
            let date = dateForWeekday(dayIndex, containing: now, calendar: calendar)
            let dayKey = TrainingProgramState.dayKey(for: date, calendar: calendar)
            let weekday = dayIndex
            switch liveScheduleDay(for: date, dataVM: dataVM, calendar: calendar) {
            case .workout(let ref):
                let workout = dataVM.workout(id: ref.libraryWorkoutId)
                let templateFocus: String = {
                    if case .training(let template) = engine.resolvedTemplateDay(on: date, state: state) {
                        return template.focus.isEmpty ? template.dayName : template.focus
                    }
                    if case .flex(let template) = engine.resolvedTemplateDay(on: date, state: state) {
                        return template.focus.isEmpty ? template.dayName : template.focus
                    }
                    return workout?.name ?? dataVM.planLabel(for: ref)
                }()
                return CoachActionMesocycleDayRecord(
                    dayIndex: weekday,
                    dayKey: dayKey,
                    dayName: shortWeekdayName(weekday),
                    focusLabel: templateFocus,
                    isRestDay: false,
                    exercises: workout.map { prescriptions(from: $0, dataVM: dataVM) } ?? []
                )
            case .rest, .unscheduled:
                return CoachActionMesocycleDayRecord(
                    dayIndex: weekday,
                    dayKey: dayKey,
                    dayName: shortWeekdayName(weekday),
                    focusLabel: "Rest Day",
                    isRestDay: true,
                    exercises: []
                )
            }
        }
    }

    private static func trainingProgramDayRecords(
        dataVM: DataManager,
        now: Date,
        calendar: Calendar
    ) -> [CoachActionMesocycleDayRecord] {
        (0..<7).map { dayIndex in
            let date = dateForWeekday(dayIndex, containing: now, calendar: calendar)
            let dayKey = TrainingProgramState.dayKey(for: date, calendar: calendar)
            switch liveScheduleDay(for: date, dataVM: dataVM, calendar: calendar) {
            case .workout(let ref):
                let workout = dataVM.workout(id: ref.libraryWorkoutId)
                return CoachActionMesocycleDayRecord(
                    dayIndex: dayIndex,
                    dayKey: dayKey,
                    dayName: shortWeekdayName(dayIndex),
                    focusLabel: workout?.name ?? dataVM.planLabel(for: ref),
                    isRestDay: false,
                    exercises: workout.map { prescriptions(from: $0, dataVM: dataVM) } ?? []
                )
            case .rest, .unscheduled:
                return CoachActionMesocycleDayRecord(
                    dayIndex: dayIndex,
                    dayKey: dayKey,
                    dayName: shortWeekdayName(dayIndex),
                    focusLabel: "Rest Day",
                    isRestDay: true,
                    exercises: []
                )
            }
        }
    }

    // MARK: - Write-back

    private static func applyPrescriptions(
        _ prescriptions: [CoachActionPrescription],
        to session: inout WorkoutSession,
        dataVM: DataManager
    ) {
        applyPrescriptions(prescriptions, to: &session.workout, dataVM: dataVM)
        let resolvedIndices = session.exerciseLogs.indices.filter {
            session.exerciseLogs[$0].workoutExercise.exerciseId != nil
        }
        for (prescriptionIndex, logIndex) in resolvedIndices.enumerated() where prescriptions.indices.contains(prescriptionIndex) {
            let row = prescriptions[prescriptionIndex]
            var log = session.exerciseLogs[logIndex]
            let previousExerciseId = log.workoutExercise.exerciseId
            let previous = prescription(from: log.workoutExercise, log: log, dataVM: dataVM)
            apply(row, to: &log.workoutExercise, dataVM: dataVM)
            if previousExerciseId != row.exerciseId {
                log.loggedSets = []
                log.prefilledSets = []
                log.prefilledSetCursor = 0
            } else if targetsChanged(from: previous, to: row) {
                applyPrefill(row, to: &log)
            }
            session.exerciseLogs[logIndex] = log
        }
        session.activeExerciseIds = session.activeExerciseIds.compactMap { id in
            session.exerciseLogs.contains(where: { $0.workoutExercise.exerciseId == id }) ? id : nil
        }
        if session.activeExerciseIds.isEmpty, let first = session.exerciseLogs.first?.workoutExercise.exerciseId {
            session.activeExerciseIds = [first]
        }
    }

    private static func applyPrescriptions(
        _ prescriptions: [CoachActionPrescription],
        to workout: inout Workout,
        dataVM: DataManager
    ) {
        let resolvedIndices = workout.exercises.indices.filter { workout.exercises[$0].exerciseId != nil }
        for (prescriptionIndex, exerciseIndex) in resolvedIndices.enumerated() where prescriptions.indices.contains(prescriptionIndex) {
            apply(prescriptions[prescriptionIndex], to: &workout.exercises[exerciseIndex], dataVM: dataVM)
        }
    }

    private static func apply(
        _ row: CoachActionPrescription,
        to exercise: inout WorkoutExercise,
        dataVM: DataManager
    ) {
        if exercise.exerciseId != row.exerciseId {
            let name = dataVM.globalExercises.first(where: { $0.id == row.exerciseId })?.name ?? row.exerciseName
            exercise.resolution = .concrete(ExerciseSnapshot(exerciseId: row.exerciseId, nameAtTimeOfLog: name))
        }
        exercise.recommendedSets = max(1, row.sets)
        if !row.reps.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            exercise.recommendedReps = row.reps
        }
    }

    private static func applyPrefill(_ row: CoachActionPrescription, to log: inout ExerciseLog) {
        guard row.targetWeightLb != nil || row.targetReps != nil || row.targetRPE != nil else { return }
        let remaining = max(0, row.sets - log.workingSetCount)
        guard remaining > 0 else { return }
        let weight = row.targetWeightLb ?? log.loggedSets.last?.weight ?? log.prefilledSets.first?.weight ?? 0
        let reps = row.targetReps ?? log.loggedSets.last?.reps ?? Int(row.reps) ?? 0
        let rest = log.workoutExercise.defaultRestTime
        let templates = (0..<remaining).map { _ in
            LoggedSet(
                id: UUID(),
                weight: weight,
                reps: max(0, reps),
                restTime: rest,
                timestamp: Date(),
                setType: .working,
                rpe: row.targetRPE
            )
        }
        log.prefilledSets = templates
        log.prefilledSetCursor = 0
    }

    private static func writeBackMesocycle(
        _ days: [CoachActionMesocycleDayRecord],
        previous: [CoachActionMesocycleDayRecord],
        dataVM: DataManager,
        now: Date,
        calendar: Calendar
    ) {
        guard !days.isEmpty else { return }
        // Capture donor workout IDs before any day is rewritten as rest.
        let previousWorkoutIds = previousWorkoutIdsByDayIndex(
            previous,
            dataVM: dataVM,
            now: now,
            calendar: calendar
        )
        if var state = dataVM.dynamicProgramState {
            let engine = PeriodizationEngine(calendar: calendar)
            guard let placement = engine.blockPlacement(on: now, state: state) else { return }
            var templates = state.program.blocks[placement.index].weeklyTemplates

            for day in days {
                let prior = previous.first(where: { $0.dayIndex == day.dayIndex })
                guard prior != day else { continue }
                let date = dateForWeekday(day.dayIndex, containing: now, calendar: calendar)
                let dayKey = day.dayKey ?? TrainingProgramState.dayKey(for: date, calendar: calendar)

                if day.isRestDay {
                    dataVM.setTrainingDayOverride(dayKey: dayKey, intent: .rest)
                    continue
                }
                if prior?.isRestDay == true {
                    dataVM.clearTrainingDayOverride(dayKey: dayKey)
                }

                if let partner = swapPartner(for: day, previous: previous, nextDays: days),
                   let donorId = previousWorkoutIds[partner.dayIndex] {
                    dataVM.setTrainingDayOverride(dayKey: dayKey, intent: .workout, planRef: .workout(donorId))
                    applyDayPrescriptions(day, toWorkoutId: donorId, dataVM: dataVM)
                    continue
                }

                switch engine.baseResolvedDay(on: date, state: state) {
                case .training(let template), .flex(let template):
                    let baseWorkoutId = state.materializedTemplateWorkoutIds[template.id]
                    let scheduledWorkoutId = liveWorkoutId(for: date, dataVM: dataVM, calendar: calendar)
                    if let scheduledWorkoutId, scheduledWorkoutId != baseWorkoutId {
                        applyDayPrescriptions(day, toWorkoutId: scheduledWorkoutId, dataVM: dataVM)
                        if prior?.focusLabel != day.focusLabel,
                           let index = templates.firstIndex(where: { $0.id == template.id }) {
                            templates[index].focus = day.focusLabel
                        }
                        continue
                    }
                    guard let index = templates.firstIndex(where: { $0.id == template.id }) else { continue }
                    templates[index].focus = day.focusLabel
                    templates[index].slots = updatedSlots(templates[index].slots, from: day.exercises)
                    if let workoutId = baseWorkoutId {
                        applyDayPrescriptions(day, toWorkoutId: workoutId, dataVM: dataVM)
                        if prior?.isRestDay == true {
                            dataVM.setTrainingDayOverride(dayKey: dayKey, intent: .workout, planRef: .workout(workoutId))
                        }
                    }
                case .rest, .unscheduled:
                    if let workoutId = liveWorkoutId(for: date, dataVM: dataVM, calendar: calendar) {
                        dataVM.setTrainingDayOverride(dayKey: dayKey, intent: .workout, planRef: .workout(workoutId))
                        applyDayPrescriptions(day, toWorkoutId: workoutId, dataVM: dataVM)
                    }
                }
            }

            state.program.blocks[placement.index].weeklyTemplates = templates
            dataVM.setDynamicProgramState(state)
            return
        }

        for day in days {
            let prior = previous.first(where: { $0.dayIndex == day.dayIndex })
            guard prior != day else { continue }
            let date = dateForWeekday(day.dayIndex, containing: now, calendar: calendar)
            let dayKey = day.dayKey ?? TrainingProgramState.dayKey(for: date, calendar: calendar)
            if day.isRestDay {
                dataVM.setTrainingDayOverride(dayKey: dayKey, intent: .rest)
                continue
            }
            if prior?.isRestDay == true {
                dataVM.clearTrainingDayOverride(dayKey: dayKey)
            }
            let workoutId: UUID?
            if let partner = swapPartner(for: day, previous: previous, nextDays: days) {
                workoutId = previousWorkoutIds[partner.dayIndex]
            } else {
                workoutId = liveWorkoutId(for: date, dataVM: dataVM, calendar: calendar)
            }
            if let workoutId, liveWorkoutId(for: date, dataVM: dataVM, calendar: calendar) != workoutId {
                dataVM.setTrainingDayOverride(dayKey: dayKey, intent: .workout, planRef: .workout(workoutId))
            }
            guard let workoutId, var workout = dataVM.workout(id: workoutId) else { continue }
            applyPrescriptions(day.exercises, to: &workout, dataVM: dataVM)
            if prior?.focusLabel != day.focusLabel, !day.focusLabel.isEmpty {
                workout.name = day.focusLabel
            }
            dataVM.updateWorkout(workout)
        }
    }

    private static func applyDayPrescriptions(
        _ day: CoachActionMesocycleDayRecord,
        toWorkoutId workoutId: UUID,
        dataVM: DataManager
    ) {
        guard var workout = dataVM.workout(id: workoutId) else { return }
        applyPrescriptions(day.exercises, to: &workout, dataVM: dataVM)
        dataVM.updateWorkout(workout)
    }

    private static func updatedSlots(
        _ slots: [SplitBuilderEditableSlot],
        from exercises: [CoachActionPrescription]
    ) -> [SplitBuilderEditableSlot] {
        slots.enumerated().map { index, slot in
            var next = slot
            guard exercises.indices.contains(index) else { return next }
            let row = exercises[index]
            next.sets = max(1, row.sets)
            if !row.reps.isEmpty { next.reps = row.reps }
            if next.suggestedExerciseOverrideId != row.exerciseId {
                next.suggestedExerciseOverrideId = row.exerciseId
                next.suggestedExerciseName = row.exerciseName
            }
            return next
        }
    }

    // MARK: - Helpers

    private static func exerciseSnapshot(
        from log: ExerciseLog,
        dataVM: DataManager
    ) -> CoachActionExerciseSnapshot? {
        guard let exerciseId = log.workoutExercise.exerciseId else { return nil }
        let lastWorking = log.loggedSets.last(where: \.countsTowardRecommendedSets)
        return CoachActionExerciseSnapshot(
            exerciseId: exerciseId,
            name: dataVM.displayName(for: log.workoutExercise),
            workingWeightLb: lastWorking?.weight ?? log.prefilledSetForUpcomingLog()?.weight,
            reps: lastWorking?.reps ?? Int(log.workoutExercise.recommendedReps),
            sets: log.workoutExercise.recommendedSets,
            recommendedReps: log.workoutExercise.recommendedReps,
            rpe: lastWorking?.rpe
        )
    }

    private static func prescription(
        from exercise: WorkoutExercise,
        log: ExerciseLog?,
        dataVM: DataManager
    ) -> CoachActionPrescription? {
        guard let exerciseId = exercise.exerciseId else { return nil }
        let lastWorking = log?.loggedSets.last(where: \.countsTowardRecommendedSets)
        return CoachActionPrescription(
            exerciseId: exerciseId,
            exerciseName: dataVM.displayName(for: exercise),
            sets: exercise.recommendedSets,
            reps: exercise.recommendedReps,
            targetWeightLb: lastWorking?.weight ?? log?.prefilledSetForUpcomingLog()?.weight,
            targetReps: lastWorking?.reps ?? Int(exercise.recommendedReps),
            targetRPE: lastWorking?.rpe ?? log?.prefilledSetForUpcomingLog()?.rpe
        )
    }

    private static func prescriptions(from workout: Workout, dataVM: DataManager) -> [CoachActionPrescription] {
        workout.exercises.compactMap { prescription(from: $0, log: nil, dataVM: dataVM) }
    }

    private static func prescriptions(
        from template: BlockWeeklyTemplate,
        dataVM: DataManager,
        state: DynamicProgramState
    ) -> [CoachActionPrescription] {
        if let workoutId = state.materializedTemplateWorkoutIds[template.id],
           let workout = dataVM.workout(id: workoutId) {
            return prescriptions(from: workout, dataVM: dataVM)
        }
        return template.slots.compactMap { slot in
            guard let exerciseId = slot.suggestedExerciseOverrideId else { return nil }
            let name = dataVM.globalExercises.first(where: { $0.id == exerciseId })?.name
                ?? slot.suggestedExerciseName
                ?? slot.label
            return CoachActionPrescription(
                exerciseId: exerciseId,
                exerciseName: name,
                sets: slot.sets,
                reps: slot.reps
            )
        }
    }

    private static func todayLibraryWorkout(
        dataVM: DataManager,
        now: Date,
        calendar: Calendar
    ) -> Workout? {
        guard let id = todayLibraryWorkoutId(dataVM: dataVM, now: now, calendar: calendar) else { return nil }
        return dataVM.workout(id: id)
    }

    private static func todayLibraryWorkoutId(
        dataVM: DataManager,
        now: Date,
        calendar: Calendar
    ) -> UUID? {
        switch dataVM.resolvedScheduleDay(for: now, calendar: calendar) {
        case .workout(let ref):
            return ref.libraryWorkoutId
        case .rest, .unscheduled:
            return nil
        }
    }

    private static func templateLibraryWorkoutId(
        dataVM: DataManager,
        currentVM: CurrentWorkoutSessionViewModel?
    ) -> UUID? {
        if let origin = currentVM?.currentSession?.sessionPlanOrigin {
            return origin.libraryWorkoutId
        }
        if let sessionWorkoutId = currentVM?.currentSession?.workout.id,
           dataVM.workout(id: sessionWorkoutId) != nil {
            return sessionWorkoutId
        }
        return nil
    }

    private static func shortWeekdayName(_ dayIndex: Int) -> String {
        let names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        guard names.indices.contains(dayIndex) else { return "Day" }
        return names[dayIndex]
    }

    private static func dateForWeekday(_ dayIndex: Int, containing date: Date, calendar: Calendar) -> Date {
        let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
        for offset in 0..<7 {
            let candidate = calendar.date(byAdding: .day, value: offset, to: start) ?? start
            if calendar.component(.weekday, from: candidate) - 1 == dayIndex {
                return candidate
            }
        }
        return calendar.startOfDay(for: date)
    }

    private static func liveScheduleDay(
        for date: Date,
        dataVM: DataManager,
        calendar: Calendar
    ) -> ResolvedScheduleDay {
        let engine = TrainingScheduleEngine(calendar: calendar)
        if let overridden = engine.resolveOverriddenDay(date: date, program: dataVM.trainingProgram) {
            return overridden
        }
        if let dyn = dataVM.dynamicProgramState {
            switch PeriodizationEngine(calendar: calendar).resolvedTemplateDay(on: date, state: dyn) {
            case .rest:
                return .rest
            case .unscheduled:
                return .unscheduled
            case .training(let template), .flex(let template):
                if let wid = dyn.materializedTemplateWorkoutIds[template.id] {
                    return .workout(.workout(wid))
                }
                return .unscheduled
            }
        }
        return engine.defaultPlan(for: date, program: dataVM.trainingProgram)
    }

    private static func previousWorkoutIdsByDayIndex(
        _ previous: [CoachActionMesocycleDayRecord],
        dataVM: DataManager,
        now: Date,
        calendar: Calendar
    ) -> [Int: UUID] {
        var ids: [Int: UUID] = [:]
        for day in previous where !day.isRestDay {
            let date = dateForWeekday(day.dayIndex, containing: now, calendar: calendar)
            if case .workout(let ref) = liveScheduleDay(for: date, dataVM: dataVM, calendar: calendar) {
                ids[day.dayIndex] = ref.libraryWorkoutId
            }
        }
        return ids
    }

    private static func liveWorkoutId(
        for date: Date,
        dataVM: DataManager,
        calendar: Calendar
    ) -> UUID? {
        if case .workout(let ref) = liveScheduleDay(for: date, dataVM: dataVM, calendar: calendar) {
            return ref.libraryWorkoutId
        }
        return nil
    }

    private static func swapPartner(
        for day: CoachActionMesocycleDayRecord,
        previous: [CoachActionMesocycleDayRecord],
        nextDays: [CoachActionMesocycleDayRecord]
    ) -> CoachActionMesocycleDayRecord? {
        guard let prior = previous.first(where: { $0.dayIndex == day.dayIndex }), prior != day else {
            return nil
        }
        return previous.first { other in
            guard other.dayIndex != day.dayIndex,
                  let otherNext = nextDays.first(where: { $0.dayIndex == other.dayIndex }),
                  otherNext != other
            else { return false }
            return sameDayContent(other, day) && sameDayContent(otherNext, prior)
        }
    }

    private static func sameDayContent(
        _ lhs: CoachActionMesocycleDayRecord,
        _ rhs: CoachActionMesocycleDayRecord
    ) -> Bool {
        lhs.isRestDay == rhs.isRestDay
            && lhs.exercises == rhs.exercises
            && lhs.focusLabel == rhs.focusLabel
    }

    private static func targetsChanged(from previous: CoachActionPrescription?, to row: CoachActionPrescription) -> Bool {
        previous?.targetWeightLb != row.targetWeightLb
            || previous?.targetReps != row.targetReps
            || previous?.targetRPE != row.targetRPE
            || previous?.sets != row.sets
    }
}

struct CoachActionLiveSnapshot {
    var session: WorkoutSession?
    var workouts: [Workout]
    var dynamicProgramState: DynamicProgramState?
    var trainingProgram: TrainingProgramState
}

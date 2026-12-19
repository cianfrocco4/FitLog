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
        let sessionSnapshots = currentVM.flatMap { sessionExerciseSnapshots(session: $0.currentSession, dataVM: dataVM) }
        let todaySnapshots = sessionSnapshots ?? todayWorkoutSnapshots(
            dataVM: dataVM,
            now: now,
            calendar: calendar
        )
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
        let sessionPrescriptions = currentVM.flatMap { sessionPrescriptions(session: $0.currentSession, dataVM: dataVM) }
        let todayPrescriptions = sessionPrescriptions ?? todayWorkoutPrescriptions(
            dataVM: dataVM,
            now: now,
            calendar: calendar
        )
        let template = templatePrescriptions(dataVM: dataVM, currentVM: currentVM)
        let days = mesocycleDayRecords(dataVM: dataVM, now: now, calendar: calendar) ?? []

        return CoachActionMutableState(
            activeSession: sessionPrescriptions.map { CoachActionSessionState(exercises: $0) },
            todayWorkout: todayPrescriptions.map { CoachActionSessionState(exercises: $0) },
            template: template.map { CoachActionTemplateState(exercises: $0) },
            mesocycleDays: days,
            exerciseNamesById: names
        )
    }

    static func writeBack(
        _ state: CoachActionMutableState,
        dataVM: DataManager,
        currentVM: CurrentWorkoutSessionViewModel?,
        now: Date = Date(),
        calendar: Calendar = .current
    ) {
        if let sessionState = state.activeSession, var session = currentVM?.currentSession, session.endTime == nil {
            applyPrescriptions(sessionState.exercises, to: &session, dataVM: dataVM)
            currentVM?.replaceCurrentSessionForCoachAction(session)
        }

        if let templateState = state.template,
           let libraryId = templateLibraryWorkoutId(dataVM: dataVM, currentVM: currentVM),
           var workout = dataVM.workout(id: libraryId) {
            let current = prescriptions(from: workout, dataVM: dataVM)
            if current != templateState.exercises {
                applyPrescriptions(templateState.exercises, to: &workout, dataVM: dataVM)
                dataVM.updateWorkout(workout)
            }
        }

        writeBackMesocycle(state.mesocycleDays, dataVM: dataVM, now: now, calendar: calendar)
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
            return trainingProgramDayRecords(dataVM: dataVM, calendar: calendar)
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
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? calendar.startOfDay(for: now)
        return (0..<7).map { dayIndex in
            let date = calendar.date(byAdding: .day, value: dayIndex, to: weekStart) ?? weekStart
            let dayKey = TrainingProgramState.dayKey(for: date, calendar: calendar)
            let weekday = calendar.component(.weekday, from: date) - 1
            let resolved = engine.resolvedTemplateDay(on: date, state: state)
            switch resolved {
            case .training(let template), .flex(let template):
                return CoachActionMesocycleDayRecord(
                    dayIndex: weekday,
                    dayKey: dayKey,
                    dayName: shortWeekdayName(weekday),
                    focusLabel: template.focus.isEmpty ? template.dayName : template.focus,
                    isRestDay: false,
                    exercises: prescriptions(from: template, dataVM: dataVM, state: state)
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
        calendar: Calendar
    ) -> [CoachActionMesocycleDayRecord] {
        dataVM.trainingProgram.cycleEntries.enumerated().compactMap { index, ref in
            guard index <= 6, let workout = dataVM.workout(id: ref.libraryWorkoutId) else { return nil }
            return CoachActionMesocycleDayRecord(
                dayIndex: index,
                dayName: workout.name,
                focusLabel: workout.name,
                isRestDay: workout.exercises.isEmpty,
                exercises: prescriptions(from: workout, dataVM: dataVM)
            )
        }
    }

    // MARK: - Write-back

    private static func applyPrescriptions(
        _ prescriptions: [CoachActionPrescription],
        to session: inout WorkoutSession,
        dataVM: DataManager
    ) {
        applyPrescriptions(prescriptions, to: &session.workout, dataVM: dataVM)
        for index in prescriptions.indices where session.exerciseLogs.indices.contains(index) {
            let row = prescriptions[index]
            var log = session.exerciseLogs[index]
            apply(row, to: &log.workoutExercise, dataVM: dataVM)
            applyPrefill(row, to: &log)
            session.exerciseLogs[index] = log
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
        for index in prescriptions.indices where workout.exercises.indices.contains(index) {
            apply(prescriptions[index], to: &workout.exercises[index], dataVM: dataVM)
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
                rpe: row.targetRPE
            )
        }
        log.prefilledSets = templates
        log.prefilledSetCursor = 0
    }

    private static func writeBackMesocycle(
        _ days: [CoachActionMesocycleDayRecord],
        dataVM: DataManager,
        now: Date,
        calendar: Calendar
    ) {
        guard !days.isEmpty else { return }
        if var state = dataVM.dynamicProgramState {
            let engine = PeriodizationEngine(calendar: calendar)
            guard let placement = engine.blockPlacement(on: now, state: state) else { return }
            var templates = state.program.blocks[placement.index].weeklyTemplates
            let weekStart = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? calendar.startOfDay(for: now)

            for day in days {
                let date = dateForDayIndex(day.dayIndex, weekStart: weekStart, calendar: calendar)
                switch engine.resolvedTemplateDay(on: date, state: state) {
                case .training(let template), .flex(let template):
                    guard let index = templates.firstIndex(where: { $0.id == template.id }) else { continue }
                    templates[index].focus = day.isRestDay ? "Rest Day" : day.focusLabel
                    templates[index].slots = updatedSlots(templates[index].slots, from: day.exercises)
                case .rest, .unscheduled:
                    if !day.isRestDay {
                        // Rest → training is represented by restoring a matching template focus when one exists.
                        if let match = templates.firstIndex(where: { $0.dayName == day.dayName || $0.focus == day.focusLabel }) {
                            templates[match].focus = day.focusLabel
                            templates[match].slots = updatedSlots(templates[match].slots, from: day.exercises)
                        }
                    }
                }
            }

            state.program.blocks[placement.index].weeklyTemplates = templates
            dataVM.setDynamicProgramState(state)
            return
        }

        guard !dataVM.trainingProgram.cycleEntries.isEmpty else { return }
        for day in days {
            guard dataVM.trainingProgram.cycleEntries.indices.contains(day.dayIndex),
                  var workout = dataVM.workout(id: dataVM.trainingProgram.cycleEntries[day.dayIndex].libraryWorkoutId)
            else { continue }
            applyPrescriptions(day.exercises, to: &workout, dataVM: dataVM)
            if !day.focusLabel.isEmpty, day.focusLabel != workout.name, !day.isRestDay {
                workout.name = day.focusLabel
            }
            dataVM.updateWorkout(workout)
        }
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

    private static func dateForDayIndex(_ dayIndex: Int, weekStart: Date, calendar: Calendar) -> Date {
        let startWeekday = calendar.component(.weekday, from: weekStart) - 1
        let delta = (dayIndex - startWeekday + 7) % 7
        return calendar.date(byAdding: .day, value: delta, to: weekStart) ?? weekStart
    }
}

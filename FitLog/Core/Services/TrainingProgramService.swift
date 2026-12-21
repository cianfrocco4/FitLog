//
//  TrainingProgramService.swift
//  FitLog
//
//  Training-program and dynamic-program mutations, rotation skips, missed-session
//  reconciliation, and schedule overrides. Callers own the in-memory program state.
//

import Foundation

@MainActor
final class TrainingProgramService {
    private let programPersistence: TrainingProgramStore
    private let dynamicPersistence: DynamicProgramStore
    private let failureReporter: PersistenceFailureReporter

    init(
        programPersistence: TrainingProgramStore,
        dynamicPersistence: DynamicProgramStore,
        failureReporter: PersistenceFailureReporter
    ) {
        self.programPersistence = programPersistence
        self.dynamicPersistence = dynamicPersistence
        self.failureReporter = failureReporter
    }

    /// Applies a candidate program after freezing past calendar assignments.
    /// Arguments are `(newProgram, currentProgram)`; the return value is the program that was stored.
    typealias ApplyAfterFreezingPast = (TrainingProgramState, TrainingProgramState) -> TrainingProgramState

    // MARK: - Persistence

    func saveTrainingProgram(_ program: TrainingProgramState) {
        if !programPersistence.saveProgram(program) {
            failureReporter.report("Could not save your training program.")
        }
    }

    /// Persists dynamic program state and syncs schedule + cycle (when materialized) into the training program.
    func saveDynamicProgramState(
        dynamicProgramState: DynamicProgramState?,
        trainingProgram: inout TrainingProgramState,
        calendar: Calendar = .current,
        applyAfterFreezingPast: ApplyAfterFreezingPast
    ) {
        if let s = dynamicProgramState {
            if !dynamicPersistence.saveActiveState(s) {
                failureReporter.report("Could not save your program.")
            }
        } else {
            dynamicPersistence.clearActiveState()
        }
        syncTrainingProgramFromDynamicProgram(
            dynamicProgramState: dynamicProgramState,
            trainingProgram: &trainingProgram,
            calendar: calendar,
            applyAfterFreezingPast: applyAfterFreezingPast
        )
        if dynamicProgramState != nil {
            saveTrainingProgram(trainingProgram)
        }
    }

    /// Writes dynamic program state without re-running sync (avoids re-entrancy when the caller already synced).
    func saveDynamicProgramStateBlobOnly(_ dynamicProgramState: DynamicProgramState?) {
        if let s = dynamicProgramState {
            dynamicPersistence.saveActiveState(s)
        } else {
            dynamicPersistence.clearActiveState()
        }
    }

    /// Replaces the active dynamic program (or clears when `nil`).
    func setDynamicProgramState(
        _ state: DynamicProgramState?,
        dynamicProgramState: inout DynamicProgramState?,
        trainingProgram: inout TrainingProgramState,
        applyAfterFreezingPast: ApplyAfterFreezingPast
    ) {
        dynamicProgramState = state
        saveDynamicProgramState(
            dynamicProgramState: dynamicProgramState,
            trainingProgram: &trainingProgram,
            applyAfterFreezingPast: applyAfterFreezingPast
        )
    }

    // MARK: - Dynamic program updates

    /// Marks a calendar day as busy for the active dynamic program (compress / shift / flex policies).
    func setDynamicProgramBusyDay(
        dayKey: String,
        isBusy: Bool,
        calendar: Calendar = .current,
        dynamicProgramState: inout DynamicProgramState?,
        trainingProgram: inout TrainingProgramState,
        applyAfterFreezingPast: ApplyAfterFreezingPast
    ) {
        guard var dyn = dynamicProgramState else { return }
        let adapter = ScheduleAdaptationService(calendar: calendar)
        let engine = PeriodizationEngine(calendar: calendar)
        adapter.setBusyDay(dayKey: dayKey, isBusy: isBusy, state: &dyn)
        if isBusy, dyn.program.busyDayPolicy == .shift,
           let d = TrainingProgramState.date(fromDayKey: dayKey, calendar: calendar),
           let placement = engine.blockPlacement(on: d, state: dyn) {
            adapter.extendBlockShift(blockId: placement.block.id, additionalDays: 1, state: &dyn)
        }
        dynamicProgramState = dyn
        saveDynamicProgramState(
            dynamicProgramState: dynamicProgramState,
            trainingProgram: &trainingProgram,
            calendar: calendar,
            applyAfterFreezingPast: applyAfterFreezingPast
        )
    }

    /// Updates the active dynamic program’s display name and persists.
    func updateDynamicProgramName(
        _ name: String,
        dynamicProgramState: inout DynamicProgramState?,
        trainingProgram: inout TrainingProgramState,
        applyAfterFreezingPast: ApplyAfterFreezingPast
    ) {
        guard var dyn = dynamicProgramState else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        dyn.program.name = trimmed
        dynamicProgramState = dyn
        saveDynamicProgramState(
            dynamicProgramState: dynamicProgramState,
            trainingProgram: &trainingProgram,
            applyAfterFreezingPast: applyAfterFreezingPast
        )
    }

    /// Updates sessions per week and preferred weekdays on the embedded dynamic program.
    func updateDynamicProgramSchedule(
        sessionsPerWeek: Int,
        preferredWeekdays: [Int],
        dynamicProgramState: inout DynamicProgramState?,
        trainingProgram: inout TrainingProgramState,
        applyAfterFreezingPast: ApplyAfterFreezingPast
    ) {
        guard var dyn = dynamicProgramState else { return }
        dyn.program.defaultSessionsPerWeek = min(max(1, sessionsPerWeek), 7)
        dyn.program.preferredWeekdays = preferredWeekdays.filter { $0 >= 1 && $0 <= 7 }.sorted()
        dynamicProgramState = dyn
        saveDynamicProgramState(
            dynamicProgramState: dynamicProgramState,
            trainingProgram: &trainingProgram,
            applyAfterFreezingPast: applyAfterFreezingPast
        )
    }

    /// Updates busy-day policy on the active dynamic program.
    func updateDynamicProgramBusyDayPolicy(
        _ policy: BusyDayPolicy,
        dynamicProgramState: inout DynamicProgramState?,
        trainingProgram: inout TrainingProgramState,
        applyAfterFreezingPast: ApplyAfterFreezingPast
    ) {
        guard var dyn = dynamicProgramState else { return }
        dyn.program.busyDayPolicy = policy
        dynamicProgramState = dyn
        saveDynamicProgramState(
            dynamicProgramState: dynamicProgramState,
            trainingProgram: &trainingProgram,
            applyAfterFreezingPast: applyAfterFreezingPast
        )
    }

    /// Updates the program timeline anchor (start of program in calendar terms).
    func updateDynamicProgramAnchorDate(
        _ date: Date,
        calendar: Calendar = .current,
        dynamicProgramState: inout DynamicProgramState?,
        trainingProgram: inout TrainingProgramState,
        applyAfterFreezingPast: ApplyAfterFreezingPast
    ) {
        guard var dyn = dynamicProgramState else { return }
        dyn.anchorDate = calendar.startOfDay(for: date)
        dynamicProgramState = dyn
        saveDynamicProgramState(
            dynamicProgramState: dynamicProgramState,
            trainingProgram: &trainingProgram,
            calendar: calendar,
            applyAfterFreezingPast: applyAfterFreezingPast
        )
    }

    /// Copies dynamic-program schedule and optional materialized cycle into the training program.
    func syncTrainingProgramFromDynamicProgram(
        dynamicProgramState: DynamicProgramState?,
        trainingProgram: inout TrainingProgramState,
        calendar: Calendar = .current,
        applyAfterFreezingPast: ApplyAfterFreezingPast
    ) {
        guard let s = dynamicProgramState else { return }
        var p = trainingProgram
        p.sessionsPerWeek = s.program.defaultSessionsPerWeek
        p.preferredWeekdays = s.program.preferredWeekdays
        p.anchorDayKey = TrainingProgramState.dayKey(for: s.anchorDate, calendar: calendar)
        p.skippedCycleTrainingDayKeys = s.skippedProgramTrainingDayKeys.sorted()

        let engine = PeriodizationEngine(calendar: calendar)
        if let placement = engine.blockPlacement(on: Date(), state: s) {
            let templates = placement.block.weeklyTemplates
            let refs: [WorkoutPlanRef] = templates.compactMap { t in
                guard let wid = s.materializedTemplateWorkoutIds[t.id] else { return nil }
                return .workout(wid)
            }
            if !templates.isEmpty, refs.count == templates.count {
                p.cycleEntries = refs
                p.cyclePhaseOffset = s.rotationPhaseOffset
            }
        }
        // When today falls before the anchor or after the program end, `blockPlacement` is nil and
        // cycle entries would otherwise stay empty while the calendar still resolves from dynamic state.
        if p.cycleEntries.isEmpty, !s.program.blocks.isEmpty {
            let anchorStart = calendar.startOfDay(for: s.anchorDate)
            let todayStart = calendar.startOfDay(for: Date())
            let fallbackBlock: ProgramBlock
            if todayStart < anchorStart {
                fallbackBlock = s.program.blocks[0]
            } else {
                fallbackBlock = s.program.blocks[s.program.blocks.count - 1]
            }
            let templates = fallbackBlock.weeklyTemplates
            let refs: [WorkoutPlanRef] = templates.compactMap { t in
                guard let wid = s.materializedTemplateWorkoutIds[t.id] else { return nil }
                return .workout(wid)
            }
            if !templates.isEmpty, refs.count == templates.count {
                p.cycleEntries = refs
                p.cyclePhaseOffset = s.rotationPhaseOffset
            }
        }
        if !p.cycleEntries.isEmpty {
            normalizeCycleDerivedFields(&p)
        } else {
            p.cyclePhaseOffset = 0
        }
        trainingProgram = applyAfterFreezingPast(p, trainingProgram)
    }

    // MARK: - Coach / suggestions

    /// One line for AI split builder / Coach prefill from the current training program.
    func planCycleContextLineForCoach(
        trainingProgram: TrainingProgramState,
        planLabel: (WorkoutPlanRef) -> String
    ) -> String {
        let p = trainingProgram
        guard !p.cycleEntries.isEmpty else {
            return "No workout rotation configured yet. Sessions per week: \(p.sessionsPerWeek)."
        }
        let names = p.cycleEntries.map { planLabel($0) }.joined(separator: " → ")
        let pool: String
        if p.preferredWeekdays.isEmpty {
            pool = "training day pool Mon–Fri (default)"
        } else {
            pool = "preferred weekdays: \(p.preferredWeekdays.sorted().map(String.init).joined(separator: ", "))"
        }
        return "Current rotation: \(names). Pattern: \(p.sessionsPerWeek)×/week, \(pool). Anchor: \(p.anchorDayKey)."
    }

    func applyTrainingProgramSuggestion(
        cycleWorkoutIds: [UUID],
        sessionsPerWeek: Int,
        preferredWeekdays: [Int],
        anchorDate: Date = Date(),
        trainingProgram: inout TrainingProgramState,
        applyAfterFreezingPast: ApplyAfterFreezingPast
    ) {
        applyTrainingProgramSuggestion(
            cycleEntries: cycleWorkoutIds.map { .workout($0) },
            sessionsPerWeek: sessionsPerWeek,
            preferredWeekdays: preferredWeekdays,
            anchorDate: anchorDate,
            trainingProgram: &trainingProgram,
            applyAfterFreezingPast: applyAfterFreezingPast
        )
    }

    func applyTrainingProgramSuggestion(
        cycleEntries: [WorkoutPlanRef],
        sessionsPerWeek: Int,
        preferredWeekdays: [Int],
        anchorDate: Date = Date(),
        trainingProgram: inout TrainingProgramState,
        applyAfterFreezingPast: ApplyAfterFreezingPast
    ) {
        var p = trainingProgram
        p.cycleEntries = cycleEntries
        p.sessionsPerWeek = min(max(1, sessionsPerWeek), 7)
        p.preferredWeekdays = preferredWeekdays
        p.anchorDayKey = TrainingProgramState.dayKey(for: anchorDate)
        p.cyclePhaseOffset = 0
        p.skippedCycleTrainingDayKeys = []
        trainingProgram = applyAfterFreezingPast(p, trainingProgram)
    }

    // MARK: - Cycle fields

    func setTrainingCycleWorkoutIds(
        _ ids: [UUID],
        trainingProgram: inout TrainingProgramState,
        applyAfterFreezingPast: ApplyAfterFreezingPast
    ) {
        setTrainingCycleEntries(
            ids.map { .workout($0) },
            trainingProgram: &trainingProgram,
            applyAfterFreezingPast: applyAfterFreezingPast
        )
    }

    func setTrainingCycleEntries(
        _ entries: [WorkoutPlanRef],
        trainingProgram: inout TrainingProgramState,
        applyAfterFreezingPast: ApplyAfterFreezingPast
    ) {
        var p = trainingProgram
        p.cycleEntries = entries
        normalizeCycleDerivedFields(&p)
        trainingProgram = applyAfterFreezingPast(p, trainingProgram)
    }

    func setTrainingSessionsPerWeek(
        _ n: Int,
        trainingProgram: inout TrainingProgramState,
        applyAfterFreezingPast: ApplyAfterFreezingPast
    ) {
        var p = trainingProgram
        p.sessionsPerWeek = min(max(1, n), 7)
        trainingProgram = applyAfterFreezingPast(p, trainingProgram)
    }

    func setTrainingPreferredWeekdays(
        _ days: [Int],
        trainingProgram: inout TrainingProgramState,
        applyAfterFreezingPast: ApplyAfterFreezingPast
    ) {
        var p = trainingProgram
        p.preferredWeekdays = days
        trainingProgram = applyAfterFreezingPast(p, trainingProgram)
    }

    func setTrainingAnchorDate(
        _ date: Date,
        trainingProgram: inout TrainingProgramState,
        applyAfterFreezingPast: ApplyAfterFreezingPast
    ) {
        var p = trainingProgram
        p.anchorDayKey = TrainingProgramState.dayKey(for: date)
        normalizeCycleDerivedFields(&p)
        trainingProgram = applyAfterFreezingPast(p, trainingProgram)
    }

    // MARK: - Rotation skip

    /// The workout that would land on `date` after skipping the current planned one.
    /// Nil when today is pinned by a day or week override, the rotation has a single workout, or nothing is planned.
    func rotationSkipPreview(
        on date: Date = Date(),
        calendar: Calendar = .current,
        trainingProgram: TrainingProgramState,
        dynamicProgramState: DynamicProgramState?,
        planLabel: (WorkoutPlanRef) -> String,
        resolvedScheduleDay: (Date, Calendar) -> ResolvedScheduleDay
    ) -> (currentName: String, nextName: String)? {
        if TrainingScheduleEngine(calendar: calendar).resolveOverriddenDay(date: date, program: trainingProgram) != nil {
            return nil
        }
        guard case .workout(let current) = resolvedScheduleDay(date, calendar) else { return nil }
        let length = rotationLength(on: date, calendar: calendar, trainingProgram: trainingProgram, dynamicProgramState: dynamicProgramState)
        guard length > 1, let next = nextRotationWorkout(
            on: date,
            calendar: calendar,
            trainingProgram: trainingProgram,
            dynamicProgramState: dynamicProgramState
        ) else { return nil }
        let currentName = planLabel(current)
        let nextName = planLabel(next)
        guard currentName != nextName else { return nil }
        return (currentName, nextName)
    }

    /// Skips the planned workout on `date` by advancing the rotation one step and clearing a same-day override.
    func skipPlannedWorkoutAndAdvanceRotation(
        on date: Date = Date(),
        calendar: Calendar = .current,
        trainingProgram: inout TrainingProgramState,
        dynamicProgramState: inout DynamicProgramState?,
        planLabel: (WorkoutPlanRef) -> String,
        resolvedScheduleDay: (Date, Calendar) -> ResolvedScheduleDay,
        applyAfterFreezingPast: ApplyAfterFreezingPast
    ) {
        guard rotationSkipPreview(
            on: date,
            calendar: calendar,
            trainingProgram: trainingProgram,
            dynamicProgramState: dynamicProgramState,
            planLabel: planLabel,
            resolvedScheduleDay: resolvedScheduleDay
        ) != nil else { return }
        let key = TrainingProgramState.dayKey(for: date, calendar: calendar)
        if var dyn = dynamicProgramState {
            let count = max(1, rotationLength(
                on: date,
                calendar: calendar,
                trainingProgram: trainingProgram,
                dynamicProgramState: dynamicProgramState
            ))
            dyn.rotationPhaseOffset = (dyn.rotationPhaseOffset + 1) % count
            dynamicProgramState = dyn
            var program = trainingProgram
            program.dayOverrides.removeValue(forKey: key)
            trainingProgram = program
            saveDynamicProgramState(
                dynamicProgramState: dynamicProgramState,
                trainingProgram: &trainingProgram,
                calendar: calendar,
                applyAfterFreezingPast: applyAfterFreezingPast
            )
            return
        }
        var program = trainingProgram
        let count = program.cycleEntries.count
        guard count > 1 else { return }
        program.cyclePhaseOffset = (program.cyclePhaseOffset + 1) % count
        program.dayOverrides.removeValue(forKey: key)
        normalizeCycleDerivedFields(&program)
        trainingProgram = applyAfterFreezingPast(program, trainingProgram)
    }

    func rotationLength(
        on date: Date,
        calendar: Calendar,
        trainingProgram: TrainingProgramState,
        dynamicProgramState: DynamicProgramState?
    ) -> Int {
        if let dyn = dynamicProgramState {
            return PeriodizationEngine(calendar: calendar)
                .blockPlacement(on: date, state: dyn)?
                .block.weeklyTemplates.count ?? 0
        }
        return trainingProgram.cycleEntries.count
    }

    func nextRotationWorkout(
        on date: Date,
        calendar: Calendar,
        trainingProgram: TrainingProgramState,
        dynamicProgramState: DynamicProgramState?
    ) -> WorkoutPlanRef? {
        if var dyn = dynamicProgramState {
            dyn.rotationPhaseOffset += 1
            let resolved = PeriodizationEngine(calendar: calendar).resolvedTemplateDay(on: date, state: dyn)
            let template: BlockWeeklyTemplate?
            switch resolved {
            case .training(let day), .flex(let day):
                template = day
            case .rest, .unscheduled:
                template = nil
            }
            guard let template, let workoutId = dyn.materializedTemplateWorkoutIds[template.id] else { return nil }
            return .workout(workoutId)
        }
        var program = trainingProgram
        program.cyclePhaseOffset += 1
        let resolved = TrainingScheduleEngine(calendar: calendar).resolve(date: date, program: program)
        guard case .workout(let ref) = resolved else { return nil }
        return ref
    }

    /// Sets the rotation anchor to this calendar day and phase so the chosen workout is “day 1” of the cycle for future default assignments.
    func realignTrainingCycleAnchor(
        to date: Date,
        for ref: WorkoutPlanRef,
        calendar: Calendar = .current,
        trainingProgram: inout TrainingProgramState,
        applyAfterFreezingPast: ApplyAfterFreezingPast
    ) {
        guard let idx = trainingProgram.cycleEntries.firstIndex(of: ref) else { return }
        var p = trainingProgram
        p.anchorDayKey = TrainingProgramState.dayKey(for: date, calendar: calendar)
        p.cyclePhaseOffset = idx
        normalizeCycleDerivedFields(&p)
        trainingProgram = applyAfterFreezingPast(p, trainingProgram)
    }

    func normalizeCycleDerivedFields(_ p: inout TrainingProgramState) {
        let n = p.cycleEntries.count
        if n == 0 {
            p.cyclePhaseOffset = 0
            p.skippedCycleTrainingDayKeys = []
            return
        }
        p.cyclePhaseOffset = ((p.cyclePhaseOffset % n) + n) % n
    }

    // MARK: - Missed sessions

    /// Missed planned workouts still outstanding in rotation order (oldest first).
    struct OutstandingMissedMakeup: Equatable, Identifiable, Sendable {
        let dayKey: String
        let missedDate: Date
        let planRef: WorkoutPlanRef
        let workout: Workout
        let templateLabel: String

        var id: String { dayKey }
    }

    /// Planned workouts the user missed that have not yet been credited (including via off-day makeup).
    func outstandingMissedMakeups(
        calendar: Calendar = .current,
        limit: Int = .max,
        dynamicProgramState: DynamicProgramState?,
        userWorkouts: [Workout]
    ) -> [OutstandingMissedMakeup] {
        guard let dyn = dynamicProgramState, limit > 0 else { return [] }
        let cal = calendar
        let pe = PeriodizationEngine(calendar: cal)
        var results: [OutstandingMissedMakeup] = []

        for dayKey in dyn.skippedProgramTrainingDayKeys.sorted() {
            if results.count >= limit { break }
            guard let date = TrainingProgramState.date(fromDayKey: dayKey, calendar: cal) else { continue }
            var probe = dyn
            probe.skippedProgramTrainingDayKeys.remove(dayKey)
            let resolved = pe.resolvedTemplateDay(on: date, state: probe)
            let template: BlockWeeklyTemplate?
            switch resolved {
            case .training(let t), .flex(let t):
                template = t
            case .rest, .unscheduled:
                template = nil
            }
            guard let template,
                  let workoutId = dyn.materializedTemplateWorkoutIds[template.id],
                  let workout = userWorkouts.first(where: { $0.id == workoutId })
            else { continue }
            results.append(OutstandingMissedMakeup(
                dayKey: dayKey,
                missedDate: date,
                planRef: .workout(workoutId),
                workout: workout,
                templateLabel: template.dayName
            ))
        }
        return results
    }

    /// Marks past days where a workout was planned but nothing was logged so the rotation does not stay stuck on missed sessions.
    func reconcileSkippedCycleTrainingDays(
        calendar: Calendar = .current,
        trainingProgram: inout TrainingProgramState,
        dynamicProgramState: inout DynamicProgramState?,
        completedSessions: [WorkoutSession],
        resolvedScheduleDay: (Date, Calendar) -> ResolvedScheduleDay,
        primaryCompletedSession: (Date, Calendar) -> WorkoutSession?,
        applyAfterFreezingPast: ApplyAfterFreezingPast,
        postBlockTransitionIfNeeded: (PeriodizationEngine, DynamicProgramState, Calendar) -> Void
    ) {
        let cal = calendar
        if var dyn = dynamicProgramState {
            let adapter = ScheduleAdaptationService(calendar: cal)
            let engine = PeriodizationEngine(calendar: cal)
            let todayStart = cal.startOfDay(for: Date())
            let yesterday = cal.date(byAdding: .day, value: -1, to: todayStart)

            let oldMissed = dyn.missedSessionDayKeys
            if let y = yesterday {
                adapter.mergeDetectedMisses(through: y, state: &dyn, completedSessions: completedSessions)
            }
            let newMisses = dyn.missedSessionDayKeys.subtracting(oldMissed)
            if dyn.program.busyDayPolicy == .shift {
                for key in newMisses {
                    if let d = TrainingProgramState.date(fromDayKey: key, calendar: cal),
                       let placement = engine.blockPlacement(on: d, state: dyn) {
                        adapter.extendBlockShift(blockId: placement.block.id, additionalDays: 1, state: &dyn)
                    }
                }
            }

            if let placement = engine.blockPlacement(on: todayStart, state: dyn), placement.index > 0 {
                for i in 0 ..< placement.index {
                    dyn.completedBlockIds.insert(dyn.program.blocks[i].id)
                }
            }

            adapter.mergeSkippedRotationKeysThroughYesterday(
                state: &dyn,
                completedSessions: completedSessions,
                dayOverrides: trainingProgram.dayOverrides,
                weekOverrides: trainingProgram.weekOverrides,
                frozenCalendarDays: trainingProgram.frozenCalendarDays
            )
            dynamicProgramState = dyn
            syncTrainingProgramFromDynamicProgram(
                dynamicProgramState: dynamicProgramState,
                trainingProgram: &trainingProgram,
                calendar: cal,
                applyAfterFreezingPast: applyAfterFreezingPast
            )
            saveTrainingProgram(trainingProgram)
            saveDynamicProgramStateBlobOnly(dynamicProgramState)
            postBlockTransitionIfNeeded(engine, dyn, cal)
            return
        }
        guard !trainingProgram.cycleEntries.isEmpty else {
            if !trainingProgram.skippedCycleTrainingDayKeys.isEmpty {
                var p = trainingProgram
                p.skippedCycleTrainingDayKeys = []
                trainingProgram = p
                saveTrainingProgram(trainingProgram)
            }
            return
        }

        // Legacy (non-dynamic) programs: same-calendar-day completion only; no off-day makeup crediting.
        let todayStart = cal.startOfDay(for: Date())
        guard let yesterday = cal.date(byAdding: .day, value: -1, to: todayStart) else { return }

        var walkStart: Date
        if let oldest = completedSessions.filter(\.isCompleted).map({ cal.startOfDay(for: $0.endTime ?? $0.startTime) }).min() {
            walkStart = oldest
        } else if let fallback = cal.date(byAdding: .day, value: -14, to: todayStart) {
            walkStart = fallback
        } else {
            walkStart = yesterday
        }

        var newSkips = Set(trainingProgram.skippedCycleTrainingDayKeys)
        var walk = walkStart
        if walk > yesterday { return }

        while walk <= yesterday {
            let dk = TrainingProgramState.dayKey(for: walk, calendar: cal)
            let planned = resolvedScheduleDay(walk, cal)
            let done = primaryCompletedSession(walk, cal) != nil
            switch planned {
            case .workout:
                if done {
                    newSkips.remove(dk)
                } else {
                    newSkips.insert(dk)
                }
            case .rest, .unscheduled:
                newSkips.remove(dk)
            }
            guard let nx = cal.date(byAdding: .day, value: 1, to: walk) else { break }
            walk = nx
        }

        let newArr = newSkips.sorted()
        if newSkips != Set(trainingProgram.skippedCycleTrainingDayKeys) {
            var p = trainingProgram
            p.skippedCycleTrainingDayKeys = newArr
            trainingProgram = p
            saveTrainingProgram(trainingProgram)
        }
    }

    // MARK: - Overrides

    func clearTrainingDayOverride(dayKey: String, trainingProgram: inout TrainingProgramState) {
        var p = trainingProgram
        p.dayOverrides.removeValue(forKey: dayKey)
        trainingProgram = p
        saveTrainingProgram(trainingProgram)
    }

    func setTrainingDayOverride(
        dayKey: String,
        intent: ScheduleDayIntent,
        planRef: WorkoutPlanRef? = nil,
        trainingProgram: inout TrainingProgramState
    ) {
        var p = trainingProgram
        p.dayOverrides[dayKey] = ScheduleDayOverride(intent: intent, planRef: planRef)
        trainingProgram = p
        saveTrainingProgram(trainingProgram)
    }

    /// Replaces the full `dayOverrides` map after a reschedule apply or undo.
    func replaceTrainingDayOverrides(
        _ overrides: [String: ScheduleDayOverride],
        trainingProgram: inout TrainingProgramState
    ) {
        var p = trainingProgram
        p.dayOverrides = overrides
        trainingProgram = p
        saveTrainingProgram(trainingProgram)
    }

    func clearWeekOverride(weekKey: String, trainingProgram: inout TrainingProgramState) {
        var p = trainingProgram
        p.weekOverrides.removeValue(forKey: weekKey)
        trainingProgram = p
        saveTrainingProgram(trainingProgram)
    }

    func setWeekDayOverride(
        weekKey: String,
        weekday: Int,
        intent: ScheduleDayIntent,
        planRef: WorkoutPlanRef? = nil,
        trainingProgram: inout TrainingProgramState
    ) {
        var p = trainingProgram
        var w = p.weekOverrides[weekKey] ?? ScheduleWeekOverride()
        if intent == .inherit {
            w.weekdayOverrides.removeValue(forKey: String(weekday))
        } else {
            w.weekdayOverrides[String(weekday)] = ScheduleDayOverride(intent: intent, planRef: planRef)
        }
        if w.weekdayOverrides.isEmpty {
            p.weekOverrides.removeValue(forKey: weekKey)
        } else {
            p.weekOverrides[weekKey] = w
        }
        trainingProgram = p
        saveTrainingProgram(trainingProgram)
    }

    func workoutDisplayName(forWorkoutId id: UUID, userWorkouts: [Workout]) -> String {
        userWorkouts.first(where: { $0.id == id })?.name ?? "Missing workout"
    }
}

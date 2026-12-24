//
//  WorkoutLibraryService.swift
//  FitLog
//
//  Workout library CRUD, flexible-slot editing, and exercise rows on library
//  workouts. Callers own the in-memory workout and training-program collections.
//

import Foundation

@MainActor
final class WorkoutLibraryService {
    private let store: WorkoutStore
    private let failureReporter: PersistenceFailureReporter

    init(
        store: WorkoutStore,
        failureReporter: PersistenceFailureReporter
    ) {
        self.store = store
        self.failureReporter = failureReporter
    }

    // MARK: - Persistence

    @discardableResult
    func saveWorkouts(_ userWorkouts: inout [Workout], globalExercises: [Exercise]) -> Bool {
        for i in userWorkouts.indices {
            userWorkouts[i].workoutKind = WorkoutKind.derived(from: userWorkouts[i], exercises: globalExercises)
        }
        let ok = store.saveWorkouts(userWorkouts)
        if !ok {
            failureReporter.report("Could not save workouts. Your last change may not persist after you quit the app.")
        }
        return ok
    }

    // MARK: - Workouts

    @discardableResult
    func createWorkout(
        name: String,
        userWorkouts: inout [Workout],
        globalExercises: [Exercise]
    ) -> UUID {
        let newWorkout = Workout(id: UUID(), name: name, exercises: [])
        userWorkouts.append(newWorkout)
        saveWorkouts(&userWorkouts, globalExercises: globalExercises)
        return newWorkout.id
    }

    @discardableResult
    func createCardioWorkout(
        name: String,
        kind: WorkoutKind = .cardio,
        userWorkouts: inout [Workout],
        globalExercises: [Exercise]
    ) -> UUID {
        let newWorkout = Workout(id: UUID(), name: name, exercises: [], workoutKind: kind)
        userWorkouts.append(newWorkout)
        saveWorkouts(&userWorkouts, globalExercises: globalExercises)
        return newWorkout.id
    }

    func workout(id: UUID, in userWorkouts: [Workout]) -> Workout? {
        userWorkouts.first { $0.id == id }
    }

    func setWorkoutKind(
        _ workout: Workout,
        kind: WorkoutKind,
        userWorkouts: inout [Workout],
        globalExercises: [Exercise]
    ) {
        guard let index = userWorkouts.firstIndex(where: { $0.id == workout.id }) else { return }
        userWorkouts[index].workoutKind = kind
        saveWorkouts(&userWorkouts, globalExercises: globalExercises)
    }

    func refreshWorkoutKind(
        workoutId: UUID,
        userWorkouts: inout [Workout],
        globalExercises: [Exercise]
    ) {
        guard let index = userWorkouts.firstIndex(where: { $0.id == workoutId }) else { return }
        userWorkouts[index].workoutKind = WorkoutKind.derived(from: userWorkouts[index], exercises: globalExercises)
        saveWorkouts(&userWorkouts, globalExercises: globalExercises)
    }

    func uniqueWorkoutName(
        _ base: String,
        excludingWorkoutId: UUID? = nil,
        userWorkouts: [Workout]
    ) -> String {
        let names = Set(
            userWorkouts
                .filter { $0.id != excludingWorkoutId }
                .map(\.name)
        )
        return store.uniqueName(base, existingWorkoutNames: names, existingTemplateNames: names)
    }

    /// Creates library workouts from split-builder templates, clamps sets, fills default reps,
    /// and moves the new workouts to the front. Returns the new workout ids in proposal order.
    @discardableResult
    func applySplitBuilderTemplates(
        workouts: [(templateName: String, exercises: [(exercise: Exercise, sets: Int, reps: String)])],
        userWorkouts: inout [Workout],
        globalExercises: [Exercise]
    ) -> [UUID] {
        var newIds: [UUID] = []
        for w in workouts {
            let name = uniqueWorkoutName(w.templateName, userWorkouts: userWorkouts)
            let id = createWorkout(name: name, userWorkouts: &userWorkouts, globalExercises: globalExercises)
            newIds.append(id)
            for ex in w.exercises {
                guard let fresh = userWorkouts.first(where: { $0.id == id }) else { break }
                let sets = min(max(1, ex.sets), 10)
                let reps = ex.reps.trimmingCharacters(in: .whitespacesAndNewlines)
                let repsFinal = reps.isEmpty ? "8-12" : reps
                _ = addExercise(
                    to: fresh,
                    exercise: ex.exercise,
                    recommendedSets: sets,
                    recommendedReps: repsFinal,
                    configurationFields: [],
                    recommendedConfigBySet: Array(repeating: [:], count: sets),
                    userWorkouts: &userWorkouts,
                    globalExercises: globalExercises
                )
            }
        }
        reorderWorkoutsPlacingIdsFirst(newIds, userWorkouts: &userWorkouts)
        saveWorkouts(&userWorkouts, globalExercises: globalExercises)
        return newIds
    }

    func deleteWorkout(
        _ workout: Workout,
        userWorkouts: inout [Workout],
        trainingProgram: inout TrainingProgramState,
        globalExercises: [Exercise],
        completedSessions: [WorkoutSession],
        calendar: Calendar = .current
    ) {
        userWorkouts.removeAll { $0.id == workout.id }
        var p = trainingProgram
        mergeFrozenPastDays(
            from: p,
            into: &p.frozenCalendarDays,
            completedSessions: completedSessions,
            calendar: calendar
        )
        p.cycleEntries.removeAll { $0.libraryWorkoutId == workout.id }
        trainingProgram = p
        saveWorkouts(&userWorkouts, globalExercises: globalExercises)
    }

    func renameWorkout(
        _ workout: Workout,
        newName: String,
        userWorkouts: inout [Workout],
        globalExercises: [Exercise]
    ) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let index = userWorkouts.firstIndex(where: { $0.id == workout.id }) else { return }
        let unique = uniqueWorkoutName(trimmed, excludingWorkoutId: workout.id, userWorkouts: userWorkouts)
        userWorkouts[index].name = unique
        saveWorkouts(&userWorkouts, globalExercises: globalExercises)
    }

    /// Slot blueprints in list order (flexible rows only).
    func flexibleSlots(from workout: Workout) -> [TemplateSlot] {
        workout.exercises.compactMap { we in
            guard case .flexible(let b) = we.resolution else { return nil }
            return b.asTemplateSlot()
        }
    }

    /// Appends a new flexible slot to a library workout. Returns the slot blueprint id, or nil if the workout was not found.
    @discardableResult
    func appendFlexibleSlot(
        toWorkoutId workoutId: UUID,
        slot: TemplateSlot,
        userWorkouts: inout [Workout],
        globalExercises: [Exercise]
    ) -> UUID? {
        guard let idx = userWorkouts.firstIndex(where: { $0.id == workoutId }) else { return nil }
        var w = userWorkouts[idx]
        let weId = UUID()
        w.exercises.append(
            WorkoutExercise(
                id: weId,
                resolution: .flexible(slot.asSlotBlueprint()),
                defaultRestTime: slot.defaultRestTime,
                recommendedSets: slot.recommendedSets,
                recommendedReps: slot.recommendedReps
            )
        )
        w.templateSlotIdByWorkoutExerciseId[weId] = slot.id
        userWorkouts[idx] = w
        saveWorkouts(&userWorkouts, globalExercises: globalExercises)
        return slot.id
    }

    /// Removes a flexible slot from the library workout by stable slot blueprint id.
    func removeFlexibleSlot(
        fromWorkoutId workoutId: UUID,
        slotId: UUID,
        userWorkouts: inout [Workout],
        globalExercises: [Exercise]
    ) {
        guard let idx = userWorkouts.firstIndex(where: { $0.id == workoutId }) else { return }
        var w = userWorkouts[idx]
        let rowsToRemove = w.exercises.filter { $0.templateSlotId == slotId }.map(\.id)
        w.exercises.removeAll { $0.templateSlotId == slotId }
        for rid in rowsToRemove {
            w.templateSlotIdByWorkoutExerciseId.removeValue(forKey: rid)
        }
        userWorkouts[idx] = w
        saveWorkouts(&userWorkouts, globalExercises: globalExercises)
    }

    /// Updates one flexible row’s blueprint (stable slot id).
    func updateFlexibleSlot(
        workoutId: UUID,
        slot: TemplateSlot,
        userWorkouts: inout [Workout],
        globalExercises: [Exercise]
    ) {
        guard let widx = userWorkouts.firstIndex(where: { $0.id == workoutId }) else { return }
        var w = userWorkouts[widx]
        guard let eidx = w.exercises.firstIndex(where: { $0.templateSlotId == slot.id }) else { return }
        var we = w.exercises[eidx]
        we.resolution = .flexible(slot.asSlotBlueprint())
        we.defaultRestTime = slot.defaultRestTime
        we.recommendedSets = slot.recommendedSets
        we.recommendedReps = slot.recommendedReps
        w.exercises[eidx] = we
        userWorkouts[widx] = w
        saveWorkouts(&userWorkouts, globalExercises: globalExercises)
    }

    func moveWorkout(
        from source: IndexSet,
        to destination: Int,
        userWorkouts: inout [Workout],
        globalExercises: [Exercise]
    ) {
        userWorkouts.move(fromOffsets: source, toOffset: destination)
        saveWorkouts(&userWorkouts, globalExercises: globalExercises)
    }

    /// After applying a split, new workouts are created by appending. Home (and similar UIs) show a
    /// prefix of the library when the list is long, so users only saw older workouts. Move new ids
    /// to the front in proposal order.
    func reorderWorkoutsPlacingIdsFirst(_ orderedLibraryIds: [UUID], userWorkouts: inout [Workout]) {
        guard !orderedLibraryIds.isEmpty else { return }
        let idSet = Set(orderedLibraryIds)
        var byId: [UUID: Workout] = [:]
        byId.reserveCapacity(userWorkouts.count)
        for w in userWorkouts { byId[w.id] = w }
        var head: [Workout] = []
        head.reserveCapacity(orderedLibraryIds.count)
        var placed = Set<UUID>()
        for id in orderedLibraryIds {
            guard !placed.contains(id), let w = byId[id] else { continue }
            placed.insert(id)
            head.append(w)
        }
        let tail = userWorkouts.filter { !idSet.contains($0.id) }
        userWorkouts = head + tail
    }

    // MARK: - Exercise CRUD on workouts

    /// Removes a row and returns a snapshot for Undo. Returns `nil` if nothing was removed.
    @discardableResult
    func deleteExerciseReturningSnapshot(
        from workout: Workout,
        exerciseId: UUID,
        userWorkouts: inout [Workout],
        globalExercises: [Exercise]
    ) -> WorkoutExerciseDeletionSnapshot? {
        guard let wIndex = userWorkouts.firstIndex(where: { $0.id == workout.id }) else { return nil }
        guard let exIndex = userWorkouts[wIndex].exercises.firstIndex(where: { $0.id == exerciseId }) else { return nil }
        let we = userWorkouts[wIndex].exercises[exIndex]
        let tid = userWorkouts[wIndex].templateSlotIdByWorkoutExerciseId[exerciseId]
        userWorkouts[wIndex].exercises.remove(at: exIndex)
        userWorkouts[wIndex].templateSlotIdByWorkoutExerciseId.removeValue(forKey: exerciseId)
        saveWorkouts(&userWorkouts, globalExercises: globalExercises)
        return WorkoutExerciseDeletionSnapshot(
            workoutId: workout.id,
            insertionIndex: exIndex,
            workoutExercise: we,
            templateSlotId: tid
        )
    }

    func restoreWorkoutExercise(
        _ snapshot: WorkoutExerciseDeletionSnapshot,
        userWorkouts: inout [Workout],
        globalExercises: [Exercise]
    ) {
        guard let wIndex = userWorkouts.firstIndex(where: { $0.id == snapshot.workoutId }) else { return }
        var w = userWorkouts[wIndex]
        guard !w.exercises.contains(where: { $0.id == snapshot.workoutExercise.id }) else { return }
        let i = min(snapshot.insertionIndex, w.exercises.count)
        w.exercises.insert(snapshot.workoutExercise, at: i)
        if let tid = snapshot.templateSlotId {
            w.templateSlotIdByWorkoutExerciseId[snapshot.workoutExercise.id] = tid
        }
        userWorkouts[wIndex] = w
        saveWorkouts(&userWorkouts, globalExercises: globalExercises)
    }

    func deleteExercise(
        from workout: Workout,
        exerciseId: UUID,
        userWorkouts: inout [Workout],
        globalExercises: [Exercise]
    ) {
        _ = deleteExerciseReturningSnapshot(
            from: workout,
            exerciseId: exerciseId,
            userWorkouts: &userWorkouts,
            globalExercises: globalExercises
        )
    }

    @discardableResult
    func moveExercise(
        in workout: Workout,
        from source: IndexSet,
        to destination: Int,
        userWorkouts: inout [Workout],
        globalExercises: [Exercise]
    ) -> Bool {
        guard let wIndex = userWorkouts.firstIndex(where: { $0.id == workout.id }) else { return false }
        let count = userWorkouts[wIndex].exercises.count
        guard count > 0 else { return false }

        let safeSource = IndexSet(source.filter { $0 >= 0 && $0 < count })
        guard !safeSource.isEmpty else { return false }
        // SwiftUI `onMove` destinations can be unstable at boundaries (especially top insert).
        // Normalize to a legal insertion target and avoid no-op move traps.
        let safeDestination = min(max(0, destination), count)
        if safeSource.count == 1,
           let from = safeSource.first,
           (from == safeDestination || from + 1 == safeDestination) {
            return false
        }

        userWorkouts[wIndex].exercises.move(fromOffsets: safeSource, toOffset: safeDestination)
        saveWorkouts(&userWorkouts, globalExercises: globalExercises)
        return true
    }

    @discardableResult
    func addExercise(
        to workout: Workout,
        exercise: Exercise,
        recommendedSets: Int,
        recommendedReps: String,
        configurationFields: [String],
        recommendedConfigBySet: [[String: String]],
        userWorkouts: inout [Workout],
        globalExercises: [Exercise]
    ) -> WorkoutExercise? {
        guard let index = userWorkouts.firstIndex(where: { $0.id == workout.id }) else { return nil }
        let weId = UUID()
        let slotId = UUID()
        let blueprint = SlotBlueprint(
            id: slotId,
            label: exercise.name,
            targetedMuscles: exercise.targetedMuscles.isEmpty ? [.other] : exercise.targetedMuscles,
            exerciseRole: exercise.exerciseRole,
            movementPattern: exercise.movementPattern,
            defaultExerciseId: exercise.id,
            defaultRestTime: 90,
            recommendedSets: recommendedSets,
            recommendedReps: recommendedReps
        )
        let we = WorkoutExercise(
            id: weId,
            resolution: .flexible(blueprint),
            defaultRestTime: 90,
            recommendedSets: recommendedSets,
            recommendedReps: recommendedReps,
            configurationFields: configurationFields,
            recommendedConfigBySet: recommendedConfigBySet
        )
        userWorkouts[index].exercises.append(we)
        userWorkouts[index].templateSlotIdByWorkoutExerciseId[weId] = slotId
        saveWorkouts(&userWorkouts, globalExercises: globalExercises)
        return we
    }

    @discardableResult
    func addCardioExercise(
        to workout: Workout,
        exercise: Exercise,
        prescription: CardioPrescription,
        userWorkouts: inout [Workout],
        globalExercises: [Exercise]
    ) -> WorkoutExercise? {
        guard let index = userWorkouts.firstIndex(where: { $0.id == workout.id }) else { return nil }
        let recommendedSets: Int = {
            switch prescription.kind {
            case .intervals:
                return max(1, prescription.intervals.reduce(0) { $0 + max(1, $1.repeatCount) })
            default:
                return 1
            }
        }()
        let recommendedReps: String = {
            switch prescription.kind {
            case .intervals: return "intervals"
            case .steadyState: return "steady"
            case .circuit: return "circuit"
            case .custom: return "cardio"
            }
        }()
        let weId = UUID()
        let slotId = UUID()
        let blueprint = SlotBlueprint(
            id: slotId,
            label: exercise.name,
            targetedMuscles: exercise.targetedMuscles.isEmpty ? [.other] : exercise.targetedMuscles,
            exerciseRole: exercise.exerciseRole,
            movementPattern: exercise.movementPattern,
            defaultExerciseId: exercise.id,
            defaultRestTime: 90,
            recommendedSets: recommendedSets,
            recommendedReps: recommendedReps,
            cardioPrescription: prescription
        )
        let we = WorkoutExercise(
            id: weId,
            resolution: .flexible(blueprint),
            defaultRestTime: 90,
            recommendedSets: recommendedSets,
            recommendedReps: recommendedReps,
            configurationFields: [],
            recommendedConfigBySet: [],
            cardioPrescription: prescription
        )
        userWorkouts[index].exercises.append(we)
        userWorkouts[index].templateSlotIdByWorkoutExerciseId[weId] = slotId
        saveWorkouts(&userWorkouts, globalExercises: globalExercises)
        return we
    }

    func updateCardioPrescription(
        workoutId: UUID,
        workoutExerciseId: UUID,
        prescription: CardioPrescription,
        userWorkouts: inout [Workout],
        globalExercises: [Exercise]
    ) {
        guard let wIndex = userWorkouts.firstIndex(where: { $0.id == workoutId }),
              let eIndex = userWorkouts[wIndex].exercises.firstIndex(where: { $0.id == workoutExerciseId })
        else { return }

        userWorkouts[wIndex].exercises[eIndex].cardioPrescription = prescription
        if case .flexible(var blueprint) = userWorkouts[wIndex].exercises[eIndex].resolution {
            blueprint.cardioPrescription = prescription
            userWorkouts[wIndex].exercises[eIndex].resolution = .flexible(blueprint)
        }

        switch prescription.kind {
        case .intervals:
            let count = max(1, prescription.intervals.reduce(0) { $0 + max(1, $1.repeatCount) })
            userWorkouts[wIndex].exercises[eIndex].recommendedSets = count
            userWorkouts[wIndex].exercises[eIndex].recommendedReps = "intervals"
        case .steadyState:
            userWorkouts[wIndex].exercises[eIndex].recommendedSets = 1
            userWorkouts[wIndex].exercises[eIndex].recommendedReps = "steady"
        case .circuit:
            userWorkouts[wIndex].exercises[eIndex].recommendedSets = 1
            userWorkouts[wIndex].exercises[eIndex].recommendedReps = "circuit"
        case .custom:
            userWorkouts[wIndex].exercises[eIndex].recommendedSets = 1
            userWorkouts[wIndex].exercises[eIndex].recommendedReps = "cardio"
        }

        saveWorkouts(&userWorkouts, globalExercises: globalExercises)
    }

    /// For each local day strictly before today, records the current full resolution (including overrides) if not already frozen.
    private func mergeFrozenPastDays(
        from oldProgram: TrainingProgramState,
        into frozen: inout [String: FrozenPlanDay],
        completedSessions: [WorkoutSession],
        calendar: Calendar
    ) {
        let engine = TrainingScheduleEngine(calendar: calendar)
        let todayStart = calendar.startOfDay(for: Date())
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: todayStart) else { return }

        let walkFrom: Date
        if let oldestLog = completedSessions.filter(\.isCompleted).map({ calendar.startOfDay(for: $0.endTime ?? $0.startTime) }).min() {
            walkFrom = oldestLog
        } else {
            walkFrom = yesterday
        }

        var walk = walkFrom
        if let cap = calendar.date(byAdding: .year, value: -3, to: todayStart) {
            let capStart = calendar.startOfDay(for: cap)
            if walk < capStart { walk = capStart }
        }
        if walk > yesterday { return }

        while walk <= yesterday {
            let key = TrainingProgramState.dayKey(for: walk, calendar: calendar)
            if frozen[key] == nil {
                let r = engine.resolve(date: walk, program: oldProgram)
                frozen[key] = FrozenPlanDay(resolved: r)
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: walk) else { break }
            walk = next
        }
    }
}

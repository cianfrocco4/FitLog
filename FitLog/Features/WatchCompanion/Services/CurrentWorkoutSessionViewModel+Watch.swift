import CarbideWatchSync
import Foundation

extension CurrentWorkoutSessionViewModel: WatchWorkoutSessionAdapter {
    func makeWatchWorkoutSnapshot(weightUnit: WatchWeightUnit) -> WatchWorkoutSnapshot {
        guard isInProgress, let session = currentSession else {
            return .inactive
        }
        guard let exerciseIndex = watchPrimaryExerciseLogIndex(),
              session.exerciseLogs.indices.contains(exerciseIndex)
        else {
            return WatchWorkoutSnapshot(
                workoutId: session.id,
                exerciseId: WatchWorkoutSnapshot.inactive.exerciseId,
                exerciseName: session.workout.name,
                setIndex: 0,
                totalSets: 0,
                prefillWeight: 0,
                prefillReps: 0,
                weightUnit: weightUnit,
                restEndsAt: restEndsAt,
                isActive: true
            )
        }

        let log = session.exerciseLogs[exerciseIndex]
        let exerciseName = watchPrefillHistory?.displayName(for: log.workoutExercise)
            ?? log.workoutExercise.snapshot?.nameAtTimeOfLog
            ?? "Exercise"
        if watchIsCardioLoggingRow(log) {
            return WatchWorkoutSnapshot(
                workoutId: session.id,
                exerciseId: log.id,
                exerciseName: exerciseName,
                setIndex: 0,
                totalSets: 0,
                prefillWeight: 0,
                prefillReps: 0,
                weightUnit: weightUnit,
                restEndsAt: restEndsAt,
                isActive: true
            )
        }

        let priorSets = watchPreviousSessionSets(for: log, exerciseIndex: exerciseIndex, session: session)
        let prefill = UpcomingSetPrefill.weightAndReps(for: log, priorSessionSets: priorSets)
        let displayWeight = watchDisplayWeight(storedPounds: prefill.storedPounds, unit: weightUnit)
        let loggedCount = log.loggedSets.count
        let totalSets = max(log.workoutExercise.recommendedSets, loggedCount + 1)

        return WatchWorkoutSnapshot(
            workoutId: session.id,
            exerciseId: log.id,
            exerciseName: exerciseName,
            setIndex: loggedCount + 1,
            totalSets: totalSets,
            prefillWeight: displayWeight,
            prefillReps: max(prefill.reps, 0),
            weightUnit: weightUnit,
            restEndsAt: restEndsAt,
            isActive: true
        )
    }

    func applyWatchLogSet(
        exerciseIndex: Int,
        weight: Double,
        reps: Int,
        restTime: Int
    ) -> Bool {
        guard let session = currentSession, session.exerciseLogs.indices.contains(exerciseIndex) else {
            return false
        }
        let log = session.exerciseLogs[exerciseIndex]
        guard !watchIsCardioLoggingRow(log) else { return false }

        let template = log.prefilledSetForUpcomingLog()
        let setType = watchResolvedSetType(from: template)
        let dropSegments = watchRepeatTemplateDropSegments(
            template: template,
            loggedWeight: weight,
            loggedReps: reps,
            setType: setType
        )
        let unilateral = watchUnilateralEntry(
            for: log,
            exerciseIndex: exerciseIndex,
            loggedWeight: weight,
            loggedReps: reps
        )
        return logSet(
            exerciseIndex: exerciseIndex,
            weight: weight,
            reps: reps,
            restTime: restTime,
            setType: setType,
            dropSegments: dropSegments,
            unilateral: unilateral
        )
    }

    func watchExerciseIndex(for exerciseId: UUID) -> Int? {
        currentSession?.exerciseLogs.firstIndex { $0.id == exerciseId }
    }

    func watchDefaultRestSeconds(exerciseIndex: Int) -> Int {
        guard let session = currentSession, session.exerciseLogs.indices.contains(exerciseIndex) else {
            return 90
        }
        let log = session.exerciseLogs[exerciseIndex]
        if let template = log.prefilledSetForUpcomingLog() {
            return template.restTime
        }
        if let last = log.loggedSets.last {
            return last.restTime
        }
        guard let targetExerciseId = log.workoutExercise.exerciseId
            ?? log.workoutExercise.snapshot?.exerciseId
        else {
            return log.workoutExercise.defaultRestTime
        }
        var latestSet: LoggedSet?
        for pastSession in watchPrefillHistory?.completedSessions ?? [] {
            for pastLog in pastSession.exerciseLogs
                where pastLog.workoutExercise.exerciseId == targetExerciseId
                || pastLog.workoutExercise.snapshot?.exerciseId == targetExerciseId {
                for set in pastLog.loggedSets {
                    if let existing = latestSet {
                        if set.timestamp > existing.timestamp { latestSet = set }
                    } else {
                        latestSet = set
                    }
                }
            }
        }
        if let recent = latestSet {
            return recent.restTime
        }
        if let override = log.sessionRestOverrideSeconds {
            return override
        }
        return log.workoutExercise.defaultRestTime
    }

    func watchStoredPounds(displayWeight: Double, unit: WatchWeightUnit) -> Double {
        switch unit {
        case .lb:
            return displayWeight
        case .kg:
            return WeightStoreConversion.storedPounds(displayValue: displayWeight, unit: .kilograms)
        }
    }

    private func watchPreviousSessionSets(
        for log: ExerciseLog,
        exerciseIndex: Int,
        session: WorkoutSession
    ) -> [LoggedSet] {
        guard let history = watchPrefillHistory else { return [] }
        let library = PreviousSessionPrefillLookup.libraryWorkout(for: session) { history.workout(id: $0) }
        return PreviousSessionPrefillLookup.sets(
            for: log,
            exerciseIndex: exerciseIndex,
            session: session,
            libraryWorkout: library,
            completedSessions: history.completedSessions
        )
    }

    private func watchPrimaryExerciseLogIndex() -> Int? {
        guard let session = currentSession else { return nil }
        if let activeId = session.activeExerciseIds.first {
            if let index = session.exerciseLogs.firstIndex(where: { $0.id == activeId }) {
                return index
            }
            return session.exerciseLogs.firstIndex { $0.workoutExercise.exerciseId == activeId }
        }
        return session.exerciseLogs.firstIndex { !$0.workoutExercise.isSlotPlaceholder }
    }

    private func watchIsCardioLoggingRow(_ log: ExerciseLog) -> Bool {
        CardioWorkoutExerciseHelpers.isCardioLoggingRow(
            log.workoutExercise,
            exercises: watchPrefillHistory?.globalExercises ?? []
        )
    }

    private func watchUpcomingPrefillSet(for log: ExerciseLog, exerciseIndex: Int) -> LoggedSet? {
        if let template = log.prefilledSetForUpcomingLog() {
            return template
        }
        guard let session = currentSession else { return nil }
        let upcomingType = watchUpcomingSetType(for: log)
        if let prior = InlineWorkoutPrefillSelection.priorSet(
            upcomingSetIndex: log.loggedSets.count,
            priorSessionSets: watchPreviousSessionSets(for: log, exerciseIndex: exerciseIndex, session: session),
            currentSets: log.loggedSets,
            upcomingSetType: upcomingType
        ) {
            return prior
        }
        return UpcomingSetPrefill.lastLoggedSet(for: log, upcomingSetType: upcomingType)
    }

    private func watchUpcomingSetType(for log: ExerciseLog) -> ExerciseSetType {
        guard let template = log.prefilledSetForUpcomingLog() else { return .working }
        return template.setType == .dropSet ? .working : template.setType
    }

    private func watchResolvedSetType(from template: LoggedSet?) -> ExerciseSetType {
        guard let template else { return .working }
        return template.setType == .dropSet ? .working : template.setType
    }

    private func watchRepeatTemplateDropSegments(
        template: LoggedSet?,
        loggedWeight: Double,
        loggedReps: Int,
        setType: ExerciseSetType
    ) -> [DropSetSegment] {
        guard setType == .working || setType == .dropSet,
              let template,
              !template.dropSegments.isEmpty,
              loggedReps == template.reps,
              abs(loggedWeight - template.weight) < 0.05
        else { return [] }
        return template.dropSegments
    }

    private func watchUnilateralEntry(
        for log: ExerciseLog,
        exerciseIndex: Int,
        loggedWeight: Double,
        loggedReps: Int
    ) -> UnilateralSetEntry? {
        guard UnilateralLogging.isUnilateral(
            log: log,
            exercises: watchPrefillHistory?.globalExercises ?? []
        ) else {
            return nil
        }
        if let source = watchUpcomingPrefillSet(for: log, exerciseIndex: exerciseIndex),
           let entry = source.unilateral,
           loggedReps == source.reps,
           abs(loggedWeight - source.weight) < 0.05 {
            return entry
        }
        return UnilateralSetEntry(
            leftWeight: loggedWeight,
            leftReps: loggedReps,
            rightWeight: loggedWeight,
            rightReps: loggedReps
        )
    }

    private func watchDisplayWeight(storedPounds: Double, unit: WatchWeightUnit) -> Double {
        switch unit {
        case .lb:
            return storedPounds
        case .kg:
            return WeightStoreConversion.displayValue(storedPounds: storedPounds, unit: .kilograms)
        }
    }
}

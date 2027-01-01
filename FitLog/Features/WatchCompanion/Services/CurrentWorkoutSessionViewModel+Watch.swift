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
        let exerciseId = log.workoutExercise.exerciseId ?? WatchWorkoutSnapshot.inactive.exerciseId
        if watchIsCardioLoggingRow(log) {
            return WatchWorkoutSnapshot(
                workoutId: session.id,
                exerciseId: exerciseId,
                exerciseName: dataManager.displayName(for: log.workoutExercise),
                setIndex: 0,
                totalSets: 0,
                prefillWeight: 0,
                prefillReps: 0,
                weightUnit: weightUnit,
                restEndsAt: restEndsAt,
                isActive: true
            )
        }

        let upcoming = watchUpcomingPrefillSet(for: log, exerciseIndex: exerciseIndex)
        let storedWeight = upcoming?.weight ?? 0
        let displayWeight = watchDisplayWeight(storedPounds: storedWeight, unit: weightUnit)
        let reps = upcoming?.reps ?? watchRecommendedReps(log.workoutExercise.recommendedReps)
        let loggedCount = log.loggedSets.count
        let totalSets = max(log.workoutExercise.recommendedSets, loggedCount + 1)

        return WatchWorkoutSnapshot(
            workoutId: session.id,
            exerciseId: exerciseId,
            exerciseName: dataManager.displayName(for: log.workoutExercise),
            setIndex: loggedCount + 1,
            totalSets: totalSets,
            prefillWeight: displayWeight,
            prefillReps: max(reps, 0),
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
        currentSession?.exerciseLogs.firstIndex { $0.workoutExercise.exerciseId == exerciseId }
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
        for pastSession in dataManager.completedSessions {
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

    private func watchPrimaryExerciseLogIndex() -> Int? {
        guard let session = currentSession else { return nil }
        if let activeId = session.activeExerciseIds.first {
            return session.exerciseLogs.firstIndex { $0.workoutExercise.exerciseId == activeId }
        }
        return session.exerciseLogs.firstIndex { !$0.workoutExercise.isSlotPlaceholder }
    }

    private func watchIsCardioLoggingRow(_ log: ExerciseLog) -> Bool {
        CardioWorkoutExerciseHelpers.isCardioLoggingRow(
            log.workoutExercise,
            exercises: dataManager.globalExercises
        )
    }

    /// Same upcoming-set source as the phone checkmark: repeat template, prior-session
    /// match, then the last in-session set of the upcoming class (working skips warm-ups).
    private func watchUpcomingPrefillSet(for log: ExerciseLog, exerciseIndex: Int) -> LoggedSet? {
        if let template = log.prefilledSetForUpcomingLog() {
            return template
        }
        let upcomingType = watchUpcomingSetType(for: log)
        if let prior = InlineWorkoutPrefillSelection.priorSet(
            upcomingSetIndex: log.loggedSets.count,
            priorSessionSets: watchPreviousSessionSets(for: log, exerciseIndex: exerciseIndex),
            currentSets: log.loggedSets,
            upcomingSetType: upcomingType
        ) {
            return prior
        }
        if upcomingType == .warmup {
            return log.loggedSets.last(where: { $0.setType == .warmup })
        }
        return log.loggedSets.last(where: { $0.setType != .warmup })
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
        guard UnilateralLogging.isUnilateral(log: log, exercises: dataManager.globalExercises) else {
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

    private func watchPreviousSessionSets(for log: ExerciseLog, exerciseIndex: Int) -> [LoggedSet] {
        guard let session = currentSession else { return [] }
        let library = PriorWorkoutSubstitutionLookup.libraryWorkout(for: session) { dataManager.workout(id: $0) }
        if let prior = PriorWorkoutSubstitutionLookup.lastPerformance(
            for: log,
            exerciseIndex: exerciseIndex,
            session: session,
            libraryWorkout: library,
            completedSessions: dataManager.completedSessions
        ) {
            return prior.sets
        }
        return watchLastCompletedLog(for: log)?.loggedSets ?? []
    }

    private func watchLastCompletedLog(for currentLog: ExerciseLog) -> ExerciseLog? {
        guard let currentWorkoutId = currentSession?.workout.id else { return nil }
        let matchIds: Set<UUID> = {
            var ids = Set<UUID>()
            if let exerciseId = currentLog.workoutExercise.exerciseId { ids.insert(exerciseId) }
            if let snapshotId = currentLog.workoutExercise.snapshot?.exerciseId { ids.insert(snapshotId) }
            return ids
        }()
        guard !matchIds.isEmpty else { return nil }

        func logMatches(_ log: ExerciseLog) -> Bool {
            if let exerciseId = log.workoutExercise.exerciseId, matchIds.contains(exerciseId) { return true }
            if let snapshotId = log.workoutExercise.snapshot?.exerciseId, matchIds.contains(snapshotId) {
                return true
            }
            return false
        }

        func latestLog(in sessions: [WorkoutSession]) -> ExerciseLog? {
            var latest: (ExerciseLog, Date)?
            for session in sessions {
                for log in session.exerciseLogs where logMatches(log) {
                    guard let lastSetTime = log.loggedSets.max(by: { $0.timestamp < $1.timestamp })?.timestamp else {
                        continue
                    }
                    if let existing = latest {
                        if lastSetTime > existing.1 {
                            latest = (log, lastSetTime)
                        }
                    } else {
                        latest = (log, lastSetTime)
                    }
                }
            }
            return latest?.0
        }

        let sameWorkoutSessions = dataManager.completedSessions.filter { $0.workout.id == currentWorkoutId }
        if let log = latestLog(in: sameWorkoutSessions) {
            return log
        }
        return latestLog(in: dataManager.completedSessions)
    }

    private func watchDisplayWeight(storedPounds: Double, unit: WatchWeightUnit) -> Double {
        switch unit {
        case .lb:
            return storedPounds
        case .kg:
            return WeightStoreConversion.displayValue(storedPounds: storedPounds, unit: .kilograms)
        }
    }

    private func watchRecommendedReps(_ raw: String) -> Int {
        let digits = raw.split(whereSeparator: { !$0.isNumber })
        if let first = digits.first, let value = Int(first) {
            return value
        }
        return 8
    }
}
